import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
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

  Future<DownloadTask> addDownload({
    required String url,
    required String fileName,
    String? thumbnailUrl,
    String? quality,
    String? resolution,
    String? downloadUrl,
    int? totalSize,
    bool isAudio = false,
  }) async {
    final path = await _service.getDownloadPath();
    final safeName = fileName.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
    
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
    
    _service.downloadFile(
      task: task,
      onProgress: (received, total, speed) {
        _updateTask(task.id,
          downloadedSize: received,
          progress: total > 0 ? received / total : 0,
          speed: speed,
          resumePosition: received, // حفظ موضع الاستئناف
        );
        _updateBubble(task);
      },
      onComplete: () {
        _updateTask(task.id,
          status: DownloadStatus.completed,
          progress: 1.0,
          speed: 0,
          completedAt: DateTime.now(),
        );
        _startNextQueued();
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
      },
      onStatusChange: (status) {
        // يمكن استخدامها لعرض حالة التحميل للمستخدم
      },
    );
  }

  void _updateTask(String id, {
    int? downloadedSize, DownloadStatus? status, double? progress,
    double? speed, String? errorMessage, DateTime? completedAt,
    DateTime? startedAt, int? resumePosition,
  }) {
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index == -1) return;
    
    _tasks[index] = _tasks[index].copyWith(
      downloadedSize: downloadedSize, status: status, progress: progress,
      speed: speed, errorMessage: errorMessage, completedAt: completedAt,
      startedAt: startedAt, resumePosition: resumePosition,
    );
    notifyListeners();
    if (status != null) _saveTasks();
  }

  Future<void> _updateBubble(DownloadTask task) async {
    if (_bubbleEnabled && await FlutterOverlayWindow.isActive()) {
      await FlutterOverlayWindow.shareData({
        'progress': task.progress,
        'speed': task.formattedSpeed,
        'fileName': task.fileName,
        'isDownloading': true,
      });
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
      for (int i = 0; i < 8; i++) {
        File('${task.savePath}.part$i').deleteSync();
      }
    } catch (_) {}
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
      if (!await FlutterOverlayWindow.isPermissionGranted()) {
        await FlutterOverlayWindow.requestPermission();
      }
      if (await FlutterOverlayWindow.isPermissionGranted()) {
        await FlutterOverlayWindow.showOverlay(
          enableDrag: true,
          height: 150,
          width: 150,
          alignment: OverlayAlignment.centerRight,
        );
      }
    } else {
      await FlutterOverlayWindow.closeOverlay();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }
}
