import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart' as overlay;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../models/download_task.dart';
import '../services/download_service.dart';

class DownloadProvider extends ChangeNotifier {
  final DownloadService _service = DownloadService();
  final List<DownloadTask> _tasks = [];
  final _uuid = const Uuid();
  
  int _maxConcurrent = 3;
  bool _notifications = true;
  bool _bubbleEnabled = false;
  
  List<DownloadTask> get tasks => List.unmodifiable(_tasks);
  List<DownloadTask> get activeTasks => _tasks.where((t) => t.isActive).toList();
  List<DownloadTask> get completedTasks => _tasks.where((t) => t.status == DownloadStatus.completed).toList();
  List<DownloadTask> get pausedTasks => _tasks.where((t) => t.status == DownloadStatus.paused).toList();
  
  int get maxConcurrent => _maxConcurrent;
  bool get notifications => _notifications;
  bool get bubbleEnabled => _bubbleEnabled;
  int get activeCount => activeTasks.length;
  double get totalSpeed => activeTasks.fold(0, (sum, t) => sum + t.speed);
  
  String get formattedTotalSpeed {
    if (totalSpeed < 1024) return '${totalSpeed.toStringAsFixed(0)} B/s';
    if (totalSpeed < 1024 * 1024) return '${(totalSpeed / 1024).toStringAsFixed(1)} KB/s';
    return '${(totalSpeed / (1024 * 1024)).toStringAsFixed(2)} MB/s';
  }

  DownloadProvider() {
    _loadData();
    _initForegroundTask();
    _listenToForegroundTaskData();
  }

  /// الاستماع للرسائل من خدمة الخلفية
  void _listenToForegroundTaskData() {
    FlutterForegroundTask.receivePort?.listen((data) {
      if (data is Map && data['action'] == 'pause_all') {
        pauseAllDownloads();
      }
    });
  }

  /// إيقاف جميع التحميلات
  Future<void> pauseAllDownloads() async {
    final activeIds = activeTasks.map((t) => t.id).toList();
    for (final id in activeIds) {
      await pauseDownload(id);
    }
  }

  // تهيئة خدمة الخلفية
  Future<void> _initForegroundTask() async {
    // طلب إذن الإشعارات لـ Android 13+
    if (Platform.isAndroid) {
      final notificationStatus = await Permission.notification.status;
      if (!notificationStatus.isGranted) {
        await Permission.notification.request();
      }
    }

    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'saaqa_download_channel',
        channelName: 'تحميلات الصاعقة',
        channelDescription: 'إشعارات التحميل النشطة',
        channelImportance: NotificationChannelImportance.DEFAULT,
        priority: NotificationPriority.DEFAULT,
        isSticky: true, // الإشعار يبقى ثابتاً
        enableVibration: false,
        playSound: false,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: true,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(1000), // تحديث كل ثانية
        autoRunOnBoot: false,
        autoRunOnMyPackageReplaced: true,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
  }

  // طلب إذن تجاهل تحسين البطارية
  Future<void> _requestBatteryOptimizationExemption() async {
    if (Platform.isAndroid) {
      final status = await Permission.ignoreBatteryOptimizations.status;
      if (!status.isGranted) {
        await Permission.ignoreBatteryOptimizations.request();
      }
    }
  }

  // بدء خدمة الخلفية
  Future<void> _startForegroundService() async {
    if (activeCount > 0) {
      // طلب إذن تجاهل تحسين البطارية
      await _requestBatteryOptimizationExemption();

      // تفعيل قفل الشاشة
      await WakelockPlus.enable();

      if (await FlutterForegroundTask.isRunningService == false) {
        await FlutterForegroundTask.startService(
          serviceId: 888,
          notificationTitle: 'الصاعقة ⚡ جاري التحميل',
          notificationText: 'يتم تحميل الملفات...',
          notificationIcon: null,
          notificationButtons: [
            const NotificationButton(id: 'pause_all', text: 'إيقاف الكل'),
          ],
          callback: _foregroundTaskCallback,
        );
      }
    }
  }

  // إيقاف خدمة الخلفية
  Future<void> _stopForegroundService() async {
    if (activeCount == 0) {
      await WakelockPlus.disable();
      if (await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.stopService();
      }
    }
  }

  // تحديث إشعار الخلفية
  Future<void> _updateForegroundNotification() async {
    if (activeCount > 0 && await FlutterForegroundTask.isRunningService) {
      final active = activeTasks.first;
      final progress = (active.progress * 100).toInt();
      final speed = active.formattedSpeed;

      await FlutterForegroundTask.updateService(
        notificationTitle: 'الصاعقة ⚡ $progress% - $speed',
        notificationText: '${active.fileName}${activeCount > 1 ? ' (+${activeCount - 1} آخر)' : ''}',
      );
    }
  }

  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();
    _maxConcurrent = prefs.getInt('max_concurrent') ?? 3;
    _notifications = prefs.getBool('notifications') ?? true;
    _bubbleEnabled = prefs.getBool('bubble') ?? false;
    
    final tasksJson = prefs.getStringList('tasks') ?? [];
    for (final json in tasksJson) {
      final task = DownloadTask.fromJson(jsonDecode(json));
      // إعادة التحميلات المتوقفة للحالة السابقة
      if (task.status == DownloadStatus.downloading) {
        _tasks.add(task.copyWith(status: DownloadStatus.paused));
      } else {
        _tasks.add(task);
      }
    }
    notifyListeners();
  }

  Future<void> _saveTasks() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('tasks', _tasks.map((t) => jsonEncode(t.toJson())).toList());
  }

  bool isYouTubeUrl(String url) => _service.isYouTubeUrl(url);

  Future<VideoInfo> getVideoInfo(String url) async {
    return isYouTubeUrl(url) 
        ? await _service.getYouTubeInfo(url) 
        : await _service.getDirectUrlInfo(url);
  }

  /// طلب إذن التخزين
  Future<bool> _requestStoragePermission() async {
    if (Platform.isAndroid) {
      // Android 13+ يحتاج إذن مختلف
      if (await Permission.manageExternalStorage.isGranted) {
        return true;
      }

      // محاولة طلب إذن التخزين
      var status = await Permission.storage.status;
      if (!status.isGranted) {
        status = await Permission.storage.request();
      }

      // لـ Android 11+
      if (!status.isGranted) {
        final manageStatus = await Permission.manageExternalStorage.request();
        return manageStatus.isGranted;
      }

      return status.isGranted;
    }
    return true;
  }

  Future<DownloadTask> addDownload({
    required String url,
    required String fileName,
    String? thumbnailUrl,
    String? quality,
    String? resolution,
    String? downloadUrl,
    int? totalSize,
    bool isAudio = false,
    String? videoId,
    int? qualityHeight,
  }) async {
    // طلب إذن التخزين
    await _requestStoragePermission();

    final path = await _service.getDownloadPath();
    final safeName = fileName.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');

    // استخراج videoId إذا لم يتم توفيره
    String? extractedVideoId = videoId;
    if (extractedVideoId == null && isYouTubeUrl(url)) {
      extractedVideoId = _service.extractVideoId(url);
    }

    final task = DownloadTask(
      id: _uuid.v4(),
      url: downloadUrl ?? url,
      fileName: safeName,
      thumbnailUrl: thumbnailUrl,
      type: isYouTubeUrl(url) ? DownloadType.youtube : DownloadType.direct,
      mediaType: isAudio ? MediaType.audio : MediaType.video,
      savePath: '$path/$safeName',
      totalSize: totalSize,
      quality: quality,
      resolution: resolution,
      createdAt: DateTime.now(),
      originalUrl: url,
      videoId: extractedVideoId,
      qualityHeight: qualityHeight,
      isAudioOnly: isAudio,
    );

    _tasks.insert(0, task);
    notifyListeners();
    await _saveTasks();

    _startDownload(task);
    return task;
  }

  void _startDownload(DownloadTask task) {
    if (activeCount >= _maxConcurrent) {
      _updateTask(task.id, status: DownloadStatus.queued);
      return;
    }

    _updateTask(task.id, status: DownloadStatus.downloading, startedAt: DateTime.now());

    // بدء خدمة الخلفية
    _startForegroundService();

    _service.downloadFile(
      task: task,
      onProgress: (received, total, speed) {
        _updateTask(task.id,
          downloadedSize: received,
          progress: total > 0 ? received / total : 0,
          speed: speed,
          resumePosition: received, // حفظ موضع الاستئناف
        );
        _updateBubble(_tasks.firstWhere((t) => t.id == task.id));
        _updateForegroundNotification();
      },
      onComplete: () {
        _updateTask(task.id,
          status: DownloadStatus.completed,
          progress: 1.0,
          speed: 0,
          completedAt: DateTime.now(),
          chunks: [], // مسح الأجزاء عند الاكتمال
        );
        _startNextQueued();
        _stopForegroundService();
      },
      onError: (error) {
        // حفظ الموضع عند الخطأ للاستئناف
        final currentTask = _tasks.firstWhere((t) => t.id == task.id);
        _updateTask(task.id,
          status: DownloadStatus.failed,
          errorMessage: error,
          speed: 0,
          resumePosition: currentTask.downloadedSize,
        );
        _startNextQueued();
        _stopForegroundService();
      },
      onStatusChange: (status) {
        // يمكن استخدامها لعرض حالة التحميل للمستخدم
      },
      onChunksUpdate: (chunks) {
        _updateTask(task.id, chunks: chunks);
      },
    );
  }

  void _updateTask(String id, {
    int? downloadedSize, DownloadStatus? status, double? progress,
    double? speed, String? errorMessage, DateTime? completedAt,
    DateTime? startedAt, int? resumePosition, List<ChunkProgress>? chunks,
  }) {
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index == -1) return;

    _tasks[index] = _tasks[index].copyWith(
      downloadedSize: downloadedSize, status: status, progress: progress,
      speed: speed, errorMessage: errorMessage, completedAt: completedAt,
      startedAt: startedAt, resumePosition: resumePosition, chunks: chunks,
    );
    notifyListeners();
    if (status != null) _saveTasks();
  }

  Future<void> _updateBubble(DownloadTask task) async {
    if (_bubbleEnabled) {
      // التأكد من أن الـ overlay نشط، إذا لم يكن نشطاً قم بتفعيله
      if (!await overlay.FlutterOverlayWindow.isActive()) {
        await _showBubbleOverlay();
      }

      if (await overlay.FlutterOverlayWindow.isActive()) {
        await overlay.FlutterOverlayWindow.shareData({
          'progress': task.progress,
          'speed': task.formattedSpeed,
          'fileName': task.fileName,
          'isDownloading': true,
        });
      }
    }
  }

  /// إظهار الفقاعة العائمة
  Future<bool> _showBubbleOverlay() async {
    try {
      if (!await overlay.FlutterOverlayWindow.isPermissionGranted()) {
        return false;
      }

      // إغلاق أي overlay موجود
      try {
        await overlay.FlutterOverlayWindow.closeOverlay();
      } catch (_) {}

      await Future.delayed(const Duration(milliseconds: 100));

      await overlay.FlutterOverlayWindow.showOverlay(
        enableDrag: true,
        height: 80,
        width: 80,
        alignment: overlay.OverlayAlignment.centerRight,
        positionGravity: overlay.PositionGravity.auto,
        flag: overlay.OverlayFlag.focusPointer,
        visibility: overlay.NotificationVisibility.visibilityPublic,
      );

      return true;
    } catch (e) {
      return false;
    }
  }

  void _startNextQueued() {
    final queued = _tasks.where((t) => t.status == DownloadStatus.queued).toList();
    if (queued.isNotEmpty && activeCount < _maxConcurrent) {
      _startDownload(queued.first);
    }
  }

  // ⏸️ إيقاف مؤقت مع حفظ موضع الاستئناف
  Future<void> pauseDownload(String id) async {
    final task = _tasks.firstWhere((t) => t.id == id);
    await _service.pauseDownload(id, task.downloadedSize);
    _updateTask(id,
      status: DownloadStatus.paused,
      speed: 0,
      resumePosition: task.downloadedSize,
    );
  }

  // ▶️ استئناف التحميل من آخر موضع
  Future<void> resumeDownload(String id) async {
    final task = _tasks.firstWhere((t) => t.id == id);
    
    if (task.canResume) {
      // جلب موضع الاستئناف المحفوظ
      final savedPosition = await _service.getResumePosition(id);
      final resumePos = savedPosition > 0 ? savedPosition : task.resumePosition;
      
      if (resumePos > 0) {
        _updateTask(id, resumePosition: resumePos, downloadedSize: resumePos);
      }
      
      _startDownload(task);
    }
  }

  void cancelDownload(String id) {
    _service.cancelDownload(id);
    _updateTask(id, status: DownloadStatus.cancelled, speed: 0);
    // حذف الملفات المؤقتة
    final task = _tasks.firstWhere((t) => t.id == id);
    _cleanTempFiles(task);
  }

  // إعادة المحاولة مع خيار البدء من جديد أو الاستئناف
  void retryDownload(String id, {bool fromStart = false}) {
    final task = _tasks.firstWhere((t) => t.id == id);
    
    if (fromStart) {
      // بدء من الصفر
      _updateTask(id, 
        status: DownloadStatus.queued, 
        progress: 0, 
        downloadedSize: 0, 
        errorMessage: null, 
        resumePosition: 0,
      );
      _cleanTempFiles(task);
      _service.clearResumePosition(id);
    } else {
      // استئناف من آخر موضع
      _updateTask(id, 
        status: DownloadStatus.queued, 
        errorMessage: null,
      );
    }
    
    _startDownload(task);
  }

  void _cleanTempFiles(DownloadTask task) {
    try {
      File('${task.savePath}.temp').deleteSync();
    } catch (_) {}
    // حذف جميع ملفات الأجزاء (حتى 256 جزء)
    for (int i = 0; i < 256; i++) {
      try {
        File('${task.savePath}.part$i').deleteSync();
      } catch (_) {}
    }
  }

  void deleteTask(String id, {bool deleteFile = false}) {
    final task = _tasks.firstWhere((t) => t.id == id);
    if (task.isActive) _service.cancelDownload(id);
    
    if (deleteFile) {
      try { File(task.savePath).deleteSync(); } catch (_) {}
    }
    _cleanTempFiles(task);
    
    _tasks.removeWhere((t) => t.id == id);
    notifyListeners();
    _saveTasks();
  }

  void clearCompleted() {
    _tasks.removeWhere((t) => t.status == DownloadStatus.completed);
    notifyListeners();
    _saveTasks();
  }

  // الإعدادات
  Future<void> setMaxConcurrent(int value) async {
    _maxConcurrent = value;
    (await SharedPreferences.getInstance()).setInt('max_concurrent', value);
    notifyListeners();
  }

  Future<void> setNotifications(bool value) async {
    _notifications = value;
    (await SharedPreferences.getInstance()).setBool('notifications', value);
    notifyListeners();
  }

  Future<void> setBubbleEnabled(bool value) async {
    _bubbleEnabled = value;
    (await SharedPreferences.getInstance()).setBool('bubble', value);

    if (value) {
      // طلب الإذن أولاً
      if (!await overlay.FlutterOverlayWindow.isPermissionGranted()) {
        await overlay.FlutterOverlayWindow.requestPermission();
        // انتظر قليلاً حتى يعود المستخدم
        await Future.delayed(const Duration(seconds: 1));
      }

      // التحقق مرة أخرى بعد طلب الإذن
      if (await overlay.FlutterOverlayWindow.isPermissionGranted()) {
        final success = await _showBubbleOverlay();
        if (!success) {
          _bubbleEnabled = false;
          (await SharedPreferences.getInstance()).setBool('bubble', false);
        }
      } else {
        // الإذن مرفوض
        _bubbleEnabled = false;
        (await SharedPreferences.getInstance()).setBool('bubble', false);
      }
    } else {
      try {
        await overlay.FlutterOverlayWindow.closeOverlay();
      } catch (_) {}
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }
}

// ============================================
// Foreground Task Callback - خدمة الخلفية
// ============================================

@pragma('vm:entry-point')
void _foregroundTaskCallback() {
  // تهيئة خدمة الخلفية
  FlutterForegroundTask.setTaskHandler(_DownloadTaskHandler());
}

/// معالج مهام التحميل في الخلفية
class _DownloadTaskHandler extends TaskHandler {
  @override
  void onStart(DateTime timestamp) {
    // بدء الخدمة
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    // يتم استدعاؤها بشكل دوري (كل ثانية)
    // التحميل يتم في الـ isolate الرئيسي
  }

  @override
  void onDestroy(DateTime timestamp) {
    // إيقاف الخدمة
  }

  @override
  void onNotificationButtonPressed(String id) {
    // معالجة ضغط أزرار الإشعار
    if (id == 'pause_all') {
      // إرسال أمر إيقاف جميع التحميلات
      FlutterForegroundTask.sendDataToMain({'action': 'pause_all'});
    }
  }

  @override
  void onNotificationPressed() {
    // فتح التطبيق عند الضغط على الإشعار
    FlutterForegroundTask.launchApp();
  }

  @override
  void onNotificationDismissed() {
    // لا نفعل شيء عند إخفاء الإشعار
  }
}
