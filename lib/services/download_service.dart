import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/download_task.dart';

class DownloadService {
  final Dio _dio = Dio();
  final YoutubeExplode _youtube = YoutubeExplode();
  final Map<String, CancelToken> _cancelTokens = {};
  
  static const int maxChunks = 8; // 8 اتصالات متزامنة
  
  DownloadService() {
    _dio.options.connectTimeout = const Duration(seconds: 30);
    _dio.options.receiveTimeout = const Duration(minutes: 60);
    _dio.options.headers = {
      'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
      'Accept': '*/*',
      'Connection': 'keep-alive',
    };
  }

  // حفظ موضع الاستئناف
  Future<void> saveResumePosition(String taskId, int position) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('resume_$taskId', position);
  }

  // جلب موضع الاستئناف
  Future<int> getResumePosition(String taskId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt('resume_$taskId') ?? 0;
  }

  // حذف موضع الاستئناف
  Future<void> clearResumePosition(String taskId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('resume_$taskId');
  }

  // التحقق من وجود ملف مؤقت وحجمه
  Future<int> getTempFileSize(String savePath) async {
    final tempFile = File('$savePath.temp');
    if (await tempFile.exists()) {
      return await tempFile.length();
    }
    return 0;
  }

  bool isYouTubeUrl(String url) {
    return url.contains('youtube.com') || url.contains('youtu.be') || url.contains('m.youtube.com');
  }

  // جلب معلومات يوتيوب مع كل الجودات
  Future<VideoInfo> getYouTubeInfo(String url) async {
    try {
      final videoId = VideoId.parseVideoId(url);
      if (videoId == null) throw Exception('رابط غير صالح');
      
      final video = await _youtube.videos.get(videoId);
      final manifest = await _youtube.videos.streamsClient.getManifest(videoId);
      
      final qualities = <VideoQuality>[];
      
      // === جودات الفيديو مع الصوت ===
      for (final stream in manifest.muxed) {
        qualities.add(VideoQuality(
          label: '🎬 ${stream.videoQuality.label} • ${stream.container.name.toUpperCase()}',
          quality: stream.videoQuality.label,
          resolution: '${stream.videoResolution.width}x${stream.videoResolution.height}',
          size: stream.size.totalBytes,
          url: stream.url.toString(),
          format: stream.container.name,
        ));
      }
      
      // === جودات فيديو عالية (بدون صوت) ===
      final bestAudio = manifest.audioOnly.withHighestBitrate();
      for (final stream in manifest.videoOnly) {
        qualities.add(VideoQuality(
          label: '🎬 ${stream.videoQuality.label} HD • ${stream.container.name.toUpperCase()}',
          quality: stream.videoQuality.label,
          resolution: '${stream.videoResolution.width}x${stream.videoResolution.height}',
          size: stream.size.totalBytes + bestAudio.size.totalBytes,
          url: stream.url.toString(),
          audioUrl: bestAudio.url.toString(),
          format: stream.container.name,
        ));
      }
      
      // === جودات الصوت فقط ===
      for (final stream in manifest.audioOnly) {
        final kbps = (stream.bitrate.bitsPerSecond / 1000).round();
        qualities.add(VideoQuality(
          label: '🎵 صوت فقط • ${kbps}kbps',
          quality: '${kbps}kbps',
          size: stream.size.totalBytes,
          url: stream.url.toString(),
          isAudioOnly: true,
          format: stream.container.name,
          bitrate: stream.bitrate.bitsPerSecond,
        ));
      }
      
      // === MP3 ===
      qualities.add(VideoQuality(
        label: '🎵 MP3 عالي الجودة',
        quality: 'MP3',
        size: bestAudio.size.totalBytes,
        url: bestAudio.url.toString(),
        isAudioOnly: true,
        format: 'mp3',
      ));
      
      // ترتيب حسب الجودة
      qualities.sort((a, b) {
        if (a.isAudioOnly != b.isAudioOnly) return a.isAudioOnly ? 1 : -1;
        return (b.size ?? 0).compareTo(a.size ?? 0);
      });
      
      return VideoInfo(
        id: video.id.value,
        title: video.title,
        author: video.author,
        thumbnailUrl: video.thumbnails.highResUrl,
        duration: video.duration,
        qualities: qualities,
      );
    } catch (e) {
      throw Exception('فشل جلب المعلومات: $e');
    }
  }

  // جلب معلومات رابط مباشر
  Future<VideoInfo> getDirectUrlInfo(String url) async {
    try {
      final response = await _dio.head(url);
      final contentLength = response.headers.value('content-length');
      final contentType = response.headers.value('content-type') ?? '';
      
      String fileName = Uri.parse(url).pathSegments.isNotEmpty 
          ? Uri.parse(url).pathSegments.last : 'file';
      
      bool isAudio = contentType.contains('audio');
      
      return VideoInfo(
        id: url.hashCode.toString(),
        title: Uri.decodeFull(fileName),
        qualities: [
          VideoQuality(
            label: isAudio ? '🎵 صوت' : '🎬 فيديو',
            quality: 'Original',
            size: contentLength != null ? int.tryParse(contentLength) : null,
            url: url,
            isAudioOnly: isAudio,
          ),
        ],
      );
    } catch (e) {
      return VideoInfo(
        id: url.hashCode.toString(),
        title: 'ملف',
        qualities: [VideoQuality(label: '🎬 الأصلي', quality: 'Original', url: url)],
      );
    }
  }

  Future<String> getDownloadPath() async {
    if (Platform.isAndroid) {
      final dir = Directory('/storage/emulated/0/Download/الصاعقة');
      if (!await dir.exists()) await dir.create(recursive: true);
      return dir.path;
    }
    final dir = await getApplicationDocumentsDirectory();
    final downloadDir = Directory('${dir.path}/الصاعقة');
    if (!await downloadDir.exists()) await downloadDir.create(recursive: true);
    return downloadDir.path;
  }

  // تحميل مع دعم الاستئناف الكامل
  Future<void> downloadFile({
    required DownloadTask task,
    required Function(int received, int total, double speed) onProgress,
    required Function() onComplete,
    required Function(String error) onError,
    Function(String status)? onStatusChange,
  }) async {
    final cancelToken = CancelToken();
    _cancelTokens[task.id] = cancelToken;
    
    try {
      // === 1. التحقق من الملف المؤقت للاستئناف ===
      int startByte = 0;
      final tempFile = File('${task.savePath}.temp');
      
      // جلب موضع الاستئناف المحفوظ
      final savedPosition = await getResumePosition(task.id);
      
      if (await tempFile.exists()) {
        final tempSize = await tempFile.length();
        // استخدام الأصغر بين الحجم الفعلي والمحفوظ
        startByte = tempSize > 0 ? tempSize : savedPosition;
        onStatusChange?.call('استئناف من ${_formatBytes(startByte)}...');
      } else if (savedPosition > 0 && task.resumePosition > 0) {
        startByte = task.resumePosition;
      }
      
      // === 2. التحقق من دعم Range requests ===
      final headResponse = await _dio.head(task.url, cancelToken: cancelToken);
      final acceptRanges = headResponse.headers.value('accept-ranges');
      final contentLength = int.tryParse(headResponse.headers.value('content-length') ?? '0') ?? 0;
      final totalSize = task.totalSize ?? contentLength;
      
      final supportsResume = acceptRanges == 'bytes';
      
      // إذا كان الملف مكتمل
      if (startByte > 0 && startByte >= totalSize) {
        await tempFile.rename(task.savePath);
        await clearResumePosition(task.id);
        onComplete();
        return;
      }
      
      // === 3. بدء التحميل ===
      if (supportsResume && totalSize > 2 * 1024 * 1024 && startByte == 0) {
        // تحميل سريع متعدد الاتصالات للملفات الجديدة الكبيرة
        onStatusChange?.call('تحميل سريع ⚡ (8 اتصالات)');
        await _multiChunkDownload(
          url: task.url,
          savePath: task.savePath,
          totalSize: totalSize,
          taskId: task.id,
          cancelToken: cancelToken,
          onProgress: onProgress,
        );
      } else {
        // تحميل مع استئناف
        if (startByte > 0 && supportsResume) {
          onStatusChange?.call('استئناف التحميل ▶️');
        } else {
          onStatusChange?.call('جاري التحميل...');
        }
        
        await _resumableDownload(
          url: task.url,
          savePath: task.savePath,
          taskId: task.id,
          startByte: supportsResume ? startByte : 0,
          totalSize: totalSize,
          cancelToken: cancelToken,
          onProgress: onProgress,
        );
      }
      
      // تنظيف بعد الاكتمال
      await clearResumePosition(task.id);
      onComplete();
      
    } on DioException catch (e) {
      if (e.type != DioExceptionType.cancel) {
        onError(_getErrorMessage(e));
      }
    } catch (e) {
      onError('خطأ: $e');
    } finally {
      _cancelTokens.remove(task.id);
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  // تحميل متعدد الاتصالات (8 أجزاء) - للملفات الجديدة
  Future<void> _multiChunkDownload({
    required String url,
    required String savePath,
    required int totalSize,
    required String taskId,
    required CancelToken cancelToken,
    required Function(int, int, double) onProgress,
  }) async {
    final chunkSize = (totalSize / maxChunks).ceil();
    final chunks = <_Chunk>[];
    
    for (int i = 0; i < maxChunks; i++) {
      final start = i * chunkSize;
      final end = (i == maxChunks - 1) ? totalSize - 1 : start + chunkSize - 1;
      if (start < totalSize) {
        chunks.add(_Chunk(i, start, end));
      }
    }
    
    final startTime = DateTime.now();
    final tempFiles = <File>[];
    int lastSavedProgress = 0;
    
    await Future.wait(chunks.map((chunk) async {
      final tempFile = File('$savePath.part${chunk.index}');
      tempFiles.add(tempFile);
      
      // التحقق من وجود جزء محمّل مسبقاً
      int chunkStart = chunk.start;
      if (await tempFile.exists()) {
        final existingSize = await tempFile.length();
        if (existingSize > 0 && existingSize < (chunk.end - chunk.start + 1)) {
          chunkStart = chunk.start + existingSize;
          chunk.downloaded = existingSize;
        }
      }
      
      if (chunkStart <= chunk.end) {
        await _dio.download(
          url,
          tempFile.path,
          cancelToken: cancelToken,
          deleteOnError: false, // لا تحذف عند الخطأ للاستئناف
          options: Options(
            headers: {'Range': 'bytes=$chunkStart-${chunk.end}'},
            receiveTimeout: const Duration(minutes: 30),
          ),
          onReceiveProgress: (received, _) {
            chunk.downloaded = (chunkStart - chunk.start) + received;
            
            int total = 0;
            for (final c in chunks) {
              total += c.downloaded;
            }
            
            final elapsed = DateTime.now().difference(startTime).inMilliseconds;
            final speed = elapsed > 0 ? (total / elapsed) * 1000 : 0.0;
            
            onProgress(total, totalSize, speed);
            
            // حفظ التقدم كل 5%
            final progress = (total / totalSize * 100).toInt();
            if (progress - lastSavedProgress >= 5) {
              lastSavedProgress = progress;
              saveResumePosition(taskId, total);
            }
          },
        );
      }
    }));
    
    // دمج الأجزاء
    final outputFile = File(savePath);
    final sink = outputFile.openWrite();
    for (final temp in tempFiles) {
      if (await temp.exists()) {
        await sink.addStream(temp.openRead());
        await temp.delete();
      }
    }
    await sink.close();
  }

  // تحميل مع استئناف - للملفات الصغيرة أو المتوقفة
  Future<void> _resumableDownload({
    required String url,
    required String savePath,
    required String taskId,
    required int startByte,
    required int totalSize,
    required CancelToken cancelToken,
    required Function(int, int, double) onProgress,
  }) async {
    final startTime = DateTime.now();
    final tempPath = '$savePath.temp';
    int lastSavedProgress = 0;
    
    await _dio.download(
      url,
      tempPath,
      cancelToken: cancelToken,
      deleteOnError: false, // مهم! لا تحذف الملف عند الإلغاء
      options: startByte > 0 ? Options(
        headers: {'Range': 'bytes=$startByte-'},
        receiveTimeout: const Duration(minutes: 30),
      ) : Options(receiveTimeout: const Duration(minutes: 30)),
      onReceiveProgress: (received, total) {
        final actualReceived = received + startByte;
        final actualTotal = totalSize > 0 ? totalSize : (total > 0 ? total + startByte : -1);
        
        final elapsed = DateTime.now().difference(startTime).inMilliseconds;
        final speed = elapsed > 0 ? (received / elapsed) * 1000 : 0.0;
        
        onProgress(actualReceived, actualTotal, speed);
        
        // حفظ التقدم كل 5%
        if (actualTotal > 0) {
          final progress = (actualReceived / actualTotal * 100).toInt();
          if (progress - lastSavedProgress >= 5) {
            lastSavedProgress = progress;
            saveResumePosition(taskId, actualReceived);
          }
        }
      },
    );
    
    // إعادة تسمية الملف عند الاكتمال
    final tempFile = File(tempPath);
    if (await tempFile.exists()) {
      await tempFile.rename(savePath);
    }
  }

  // إيقاف مؤقت مع حفظ موضع الاستئناف
  Future<int> pauseDownload(String taskId, int currentPosition) async {
    _cancelTokens[taskId]?.cancel('paused');
    // حفظ الموضع للاستئناف لاحقاً
    await saveResumePosition(taskId, currentPosition);
    return currentPosition;
  }

  void cancelDownload(String taskId) {
    _cancelTokens[taskId]?.cancel('cancelled');
    clearResumePosition(taskId);
  }

  String _getErrorMessage(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout: return 'انتهت مهلة الاتصال';
      case DioExceptionType.receiveTimeout: return 'انتهت مهلة الاستقبال';
      case DioExceptionType.connectionError: return 'خطأ في الاتصال بالإنترنت';
      default: return e.message ?? 'خطأ غير معروف';
    }
  }

  void dispose() {
    _youtube.close();
    _cancelTokens.values.forEach((t) => t.cancel());
  }
}

class _Chunk {
  final int index;
  final int start;
  final int end;
  int downloaded = 0;
  _Chunk(this.index, this.start, this.end);
}
