import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' hide VideoQuality;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/download_task.dart';
import 'video_extractor.dart';

class DownloadService {
  final Dio _dio = Dio();
  YoutubeExplode _youtube = YoutubeExplode();
  final VideoExtractor _extractor = VideoExtractor();
  final Map<String, CancelToken> _cancelTokens = {};
  final Map<String, bool> _isCancelled = {};

  DownloadService() {
    _dio.options.connectTimeout = const Duration(seconds: 60);
    _dio.options.receiveTimeout = const Duration(minutes: 60);
    _dio.options.followRedirects = true;
    _dio.options.maxRedirects = 10;
  }

  void _refreshYoutubeClient() {
    try {
      _youtube.close();
    } catch (_) {}
    _youtube = YoutubeExplode();
  }

  Future<void> saveResumePosition(String taskId, int position) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('resume_$taskId', position);
  }

  Future<int> getResumePosition(String taskId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt('resume_$taskId') ?? 0;
  }

  Future<void> clearResumePosition(String taskId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('resume_$taskId');
  }

  bool isYouTubeUrl(String url) {
    return url.contains('youtube.com') || url.contains('youtu.be') || url.contains('m.youtube.com');
  }

  String? extractVideoId(String url) {
    url = url.trim();

    // أنماط روابط يوتيوب المختلفة
    final patterns = [
      RegExp(r'youtube\.com/watch\?v=([a-zA-Z0-9_-]{11})'),
      RegExp(r'youtube\.com/embed/([a-zA-Z0-9_-]{11})'),
      RegExp(r'youtube\.com/v/([a-zA-Z0-9_-]{11})'),
      RegExp(r'youtube\.com/shorts/([a-zA-Z0-9_-]{11})'),
      RegExp(r'youtu\.be/([a-zA-Z0-9_-]{11})'),
      RegExp(r'm\.youtube\.com/watch\?v=([a-zA-Z0-9_-]{11})'),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(url);
      if (match != null) {
        return match.group(1);
      }
    }

    // إذا كان الإدخال هو الـ ID مباشرة
    if (RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(url)) {
      return url;
    }

    return null;
  }

  // جلب معلومات يوتيوب
  Future<VideoInfo> getYouTubeInfo(String url) async {
    final videoId = extractVideoId(url);
    if (videoId == null) {
      throw Exception('رابط يوتيوب غير صالح');
    }

    _refreshYoutubeClient();

    try {
      final video = await _youtube.videos.get(videoId);
      final manifest = await _youtube.videos.streamsClient.getManifest(videoId);

      final qualities = <VideoQuality>[];

      // جودات الفيديو مع الصوت
      for (final stream in manifest.muxed) {
        qualities.add(VideoQuality(
          label: '🎬 ${stream.videoResolution.height}p',
          quality: '${stream.videoResolution.height}p',
          resolution: '${stream.videoResolution.width}x${stream.videoResolution.height}',
          size: stream.size.totalBytes,
          url: stream.url.toString(),
          format: stream.container.name,
          height: stream.videoResolution.height,
        ));
      }

      // جودات الصوت
      if (manifest.audioOnly.isNotEmpty) {
        final bestAudio = manifest.audioOnly.withHighestBitrate();

        // فيديو عالي الجودة
        for (final stream in manifest.videoOnly) {
          qualities.add(VideoQuality(
            label: '🎬 ${stream.videoResolution.height}p HD',
            quality: '${stream.videoResolution.height}p',
            resolution: '${stream.videoResolution.width}x${stream.videoResolution.height}',
            size: stream.size.totalBytes + bestAudio.size.totalBytes,
            url: stream.url.toString(),
            audioUrl: bestAudio.url.toString(),
            format: stream.container.name,
            height: stream.videoResolution.height,
          ));
        }

        // صوت فقط
        for (final stream in manifest.audioOnly) {
          final kbps = (stream.bitrate.bitsPerSecond / 1000).round();
          qualities.add(VideoQuality(
            label: '🎵 صوت ${kbps}kbps',
            quality: '${kbps}kbps',
            size: stream.size.totalBytes,
            url: stream.url.toString(),
            isAudioOnly: true,
            format: stream.container.name,
            bitrate: stream.bitrate.bitsPerSecond,
          ));
        }

        // MP3
        qualities.add(VideoQuality(
          label: '🎵 MP3',
          quality: 'MP3',
          size: bestAudio.size.totalBytes,
          url: bestAudio.url.toString(),
          isAudioOnly: true,
          format: 'mp3',
        ));
      }

      // ترتيب
      qualities.sort((a, b) {
        if (a.isAudioOnly != b.isAudioOnly) return a.isAudioOnly ? 1 : -1;
        return (b.size ?? 0).compareTo(a.size ?? 0);
      });

      return VideoInfo(
        id: videoId,
        title: video.title,
        author: video.author,
        thumbnailUrl: video.thumbnails.highResUrl,
        duration: video.duration,
        qualities: qualities,
      );
    } catch (e) {
      throw Exception('فشل جلب معلومات الفيديو: $e');
    }
  }

  // جلب رابط جديد للتحميل
  Future<String?> getFreshStreamUrl(String videoId, int? height, bool isAudio) async {
    try {
      _refreshYoutubeClient();

      // محاولة جلب الـ manifest مع إعادة المحاولة
      StreamManifest? manifest;
      for (int retry = 0; retry < 3; retry++) {
        try {
          manifest = await _youtube.videos.streamsClient.getManifest(videoId);
          break;
        } catch (e) {
          if (retry == 2) rethrow;
          await Future.delayed(Duration(milliseconds: 500 * (retry + 1)));
          _refreshYoutubeClient();
        }
      }

      if (manifest == null) return null;

      if (isAudio) {
        // صوت فقط
        if (manifest.audioOnly.isNotEmpty) {
          return manifest.audioOnly.withHighestBitrate().url.toString();
        }
        // fallback: استخدم muxed وسنحصل على الصوت منه
        if (manifest.muxed.isNotEmpty) {
          return manifest.muxed.withHighestBitrate().url.toString();
        }
      } else {
        // فيديو - البحث عن الجودة المطلوبة
        if (height != null && height > 0) {
          // أولاً في muxed (فيديو + صوت معاً)
          for (final stream in manifest.muxed) {
            if (stream.videoResolution.height == height) {
              return stream.url.toString();
            }
          }

          // ابحث عن أقرب جودة في muxed
          if (manifest.muxed.isNotEmpty) {
            final sorted = manifest.muxed.toList()
              ..sort((a, b) => (a.videoResolution.height - height).abs()
                  .compareTo((b.videoResolution.height - height).abs()));
            return sorted.first.url.toString();
          }
        }

        // أعلى جودة متاحة
        if (manifest.muxed.isNotEmpty) {
          return manifest.muxed.withHighestBitrate().url.toString();
        }
      }

      return null;
    } catch (e) {
      // في حالة الخطأ، أعد null لنعرض رسالة للمستخدم
      return null;
    }
  }

  Future<VideoInfo> getDirectUrlInfo(String url) async {
    // التحقق إذا كان الرابط صفحة HTML (embed)
    if (_isEmbedPage(url)) {
      final extracted = await _extractor.extractFromUrl(url);
      if (extracted != null) {
        // محاولة جلب حجم الفيديو
        int? size;
        try {
          final headResp = await _dio.head(extracted.url);
          size = int.tryParse(headResp.headers.value('content-length') ?? '');
        } catch (_) {}

        return VideoInfo(
          id: url.hashCode.toString(),
          title: extracted.title,
          thumbnailUrl: extracted.thumbnail,
          qualities: [
            VideoQuality(
              label: extracted.type == ExtractedVideoType.hls ? '🎬 HLS Stream' : '🎬 الأصلي',
              quality: 'Original',
              size: size,
              url: extracted.url,
            ),
          ],
        );
      }
    }

    // رابط مباشر عادي
    try {
      final response = await _dio.head(url);
      final contentLength = response.headers.value('content-length');
      final contentType = response.headers.value('content-type') ?? '';

      // إذا كان HTML، حاول استخراج الفيديو
      if (contentType.contains('text/html')) {
        final extracted = await _extractor.extractFromUrl(url);
        if (extracted != null) {
          int? size;
          try {
            final headResp = await _dio.head(extracted.url);
            size = int.tryParse(headResp.headers.value('content-length') ?? '');
          } catch (_) {}

          return VideoInfo(
            id: url.hashCode.toString(),
            title: extracted.title,
            thumbnailUrl: extracted.thumbnail,
            qualities: [
              VideoQuality(
                label: extracted.type == ExtractedVideoType.hls ? '🎬 HLS Stream' : '🎬 الأصلي',
                quality: 'Original',
                size: size,
                url: extracted.url,
              ),
            ],
          );
        }
      }

      String fileName = Uri.parse(url).pathSegments.isNotEmpty
          ? Uri.parse(url).pathSegments.last : 'file';

      return VideoInfo(
        id: url.hashCode.toString(),
        title: Uri.decodeFull(fileName),
        qualities: [
          VideoQuality(
            label: '🎬 الأصلي',
            quality: 'Original',
            size: contentLength != null ? int.tryParse(contentLength) : null,
            url: url,
          ),
        ],
      );
    } catch (e) {
      // في حالة فشل HEAD، حاول استخراج من الصفحة
      final extracted = await _extractor.extractFromUrl(url);
      if (extracted != null) {
        return VideoInfo(
          id: url.hashCode.toString(),
          title: extracted.title,
          thumbnailUrl: extracted.thumbnail,
          qualities: [
            VideoQuality(
              label: extracted.type == ExtractedVideoType.hls ? '🎬 HLS Stream' : '🎬 الأصلي',
              quality: 'Original',
              url: extracted.url,
            ),
          ],
        );
      }

      return VideoInfo(
        id: url.hashCode.toString(),
        title: 'ملف',
        qualities: [VideoQuality(label: '🎬 الأصلي', quality: 'Original', url: url)],
      );
    }
  }

  /// التحقق إذا كان الرابط صفحة embed
  bool _isEmbedPage(String url) {
    final embedPatterns = [
      'embed',
      'player',
      'watch',
      'video',
      'play',
      '.html',
      '.php',
    ];
    final lowerUrl = url.toLowerCase();
    return embedPatterns.any((p) => lowerUrl.contains(p));
  }

  Future<String> getDownloadPath() async {
    if (Platform.isAndroid) {
      // محاولة استخدام مجلد التنزيلات العام
      try {
        final dir = Directory('/storage/emulated/0/Download/الصاعقة');
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
        // اختبار الكتابة
        final testFile = File('${dir.path}/.test');
        await testFile.writeAsString('test');
        await testFile.delete();
        return dir.path;
      } catch (_) {
        // fallback إلى مجلد التطبيق
        final appDir = await getApplicationDocumentsDirectory();
        final downloadDir = Directory('${appDir.path}/Downloads');
        if (!await downloadDir.exists()) {
          await downloadDir.create(recursive: true);
        }
        return downloadDir.path;
      }
    }
    final dir = await getApplicationDocumentsDirectory();
    final downloadDir = Directory('${dir.path}/الصاعقة');
    if (!await downloadDir.exists()) await downloadDir.create(recursive: true);
    return downloadDir.path;
  }

  // التحميل الرئيسي
  Future<void> downloadFile({
    required DownloadTask task,
    required Function(int received, int total, double speed) onProgress,
    required Function() onComplete,
    required Function(String error) onError,
    Function(String status)? onStatusChange,
    Function(List<ChunkProgress> chunks)? onChunksUpdate,
  }) async {
    _isCancelled[task.id] = false;
    final cancelToken = CancelToken();
    _cancelTokens[task.id] = cancelToken;

    try {
      String downloadUrl = task.url;

      // إذا كان يوتيوب، جلب رابط جديد دائماً
      if (task.type == DownloadType.youtube) {
        onStatusChange?.call('جاري تحضير الرابط...');

        String? videoId = task.videoId;
        if (videoId == null && task.originalUrl != null) {
          videoId = extractVideoId(task.originalUrl!);
        }
        if (videoId == null) {
          videoId = extractVideoId(task.url);
        }

        if (videoId != null) {
          final freshUrl = await getFreshStreamUrl(
            videoId,
            task.qualityHeight,
            task.isAudioOnly ?? false,
          );

          if (freshUrl != null) {
            downloadUrl = freshUrl;
          } else {
            onError('فشل الحصول على رابط التحميل - جرب جودة أخرى');
            return;
          }
        }
      }

      onStatusChange?.call('جاري التحميل ⚡');

      await _downloadWithDio(
        url: downloadUrl,
        savePath: task.savePath,
        taskId: task.id,
        cancelToken: cancelToken,
        onProgress: onProgress,
        knownSize: task.totalSize,
        onChunksUpdate: onChunksUpdate,
      );

      if (!(_isCancelled[task.id] ?? false)) {
        await clearResumePosition(task.id);
        onComplete();
      }

    } catch (e) {
      if (!(_isCancelled[task.id] ?? false)) {
        final msg = e.toString();
        if (msg.contains('403') || msg.contains('Forbidden')) {
          onError('انتهت صلاحية الرابط - اضغط إعادة المحاولة');
        } else if (msg.contains('SocketException') || msg.contains('Connection')) {
          onError('خطأ في الاتصال - تحقق من الإنترنت');
        } else if (msg.contains('cancel')) {
          // تم الإلغاء، لا تفعل شيء
        } else {
          final errMsg = e.toString();
          onError('خطأ: ${errMsg.length > 80 ? errMsg.substring(0, 80) : errMsg}');
        }
      }
    } finally {
      _cancelTokens.remove(task.id);
    }
  }

  // عدد الأجزاء المتوازية - 256 جزء لأقصى سرعة
  static const int _parallelChunks = 256;

  Future<void> _downloadWithDio({
    required String url,
    required String savePath,
    required String taskId,
    required CancelToken cancelToken,
    required Function(int, int, double) onProgress,
    int? knownSize,
    Function(List<ChunkProgress> chunks)? onChunksUpdate,
  }) async {
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(minutes: 30),
      headers: {
        'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
        'Accept': '*/*',
        'Accept-Encoding': 'identity',
      },
    ));

    try {
      int contentLength = knownSize ?? 0;

      // 1. جلب حجم الملف إذا لم يكن معروفاً
      if (contentLength == 0) {
        try {
          final headResponse = await dio.head(url);
          contentLength = int.tryParse(
            headResponse.headers.value('content-length') ?? '0'
          ) ?? 0;
        } catch (_) {
          // فشل HEAD، سنحاول GET مع Range
        }
      }

      // 2. اختبار دعم Range بطلب صغير
      bool supportsRange = false;
      try {
        final testResponse = await dio.get(
          url,
          options: Options(
            headers: {'Range': 'bytes=0-1'},
            validateStatus: (s) => s == 206 || s == 200,
          ),
        );
        supportsRange = testResponse.statusCode == 206;

        // حاول الحصول على الحجم من Content-Range
        if (testResponse.headers.value('content-range') != null) {
          final range = testResponse.headers.value('content-range')!;
          final match = RegExp(r'/(\d+)').firstMatch(range);
          if (match != null) {
            contentLength = int.parse(match.group(1)!);
          }
        }
      } catch (_) {
        supportsRange = false;
      }

      // إذا كان الحجم صغير (<2MB) أو لا يدعم Range، استخدم التحميل العادي
      if (!supportsRange || contentLength < 1024 * 1024 * 2) {
        await _downloadSingleStream(
          dio: dio,
          url: url,
          savePath: savePath,
          taskId: taskId,
          cancelToken: cancelToken,
          onProgress: onProgress,
        );
        return;
      }

      // 3. التحميل المتوازي للملفات الكبيرة
      await _downloadParallel(
        dio: dio,
        url: url,
        savePath: savePath,
        taskId: taskId,
        totalSize: contentLength,
        cancelToken: cancelToken,
        onProgress: onProgress,
        onChunksUpdate: onChunksUpdate,
      );

    } finally {
      dio.close();
    }
  }

  // تحميل عادي (stream واحد)
  Future<void> _downloadSingleStream({
    required Dio dio,
    required String url,
    required String savePath,
    required String taskId,
    required CancelToken cancelToken,
    required Function(int, int, double) onProgress,
  }) async {
    final tempPath = '$savePath.temp';
    int lastReceived = 0;
    DateTime lastTime = DateTime.now();
    double currentSpeed = 0;

    await dio.download(
      url,
      tempPath,
      cancelToken: cancelToken,
      deleteOnError: false,
      onReceiveProgress: (received, total) {
        if (_isCancelled[taskId] == true) {
          cancelToken.cancel('user_cancelled');
          return;
        }

        final now = DateTime.now();
        final elapsed = now.difference(lastTime).inMilliseconds;
        if (elapsed >= 300) {
          currentSpeed = ((received - lastReceived) / elapsed) * 1000;
          lastReceived = received;
          lastTime = now;
        }

        onProgress(received, total > 0 ? total : received, currentSpeed);
      },
    );

    // إعادة تسمية الملف
    final tempFile = File(tempPath);
    if (await tempFile.exists()) {
      final finalFile = File(savePath);
      if (await finalFile.exists()) await finalFile.delete();
      await tempFile.rename(savePath);
    }
  }

  // التحميل المتوازي - تقسيم الملف لأجزاء
  Future<void> _downloadParallel({
    required Dio dio,
    required String url,
    required String savePath,
    required String taskId,
    required int totalSize,
    required CancelToken cancelToken,
    required Function(int, int, double) onProgress,
    Function(List<ChunkProgress> chunks)? onChunksUpdate,
  }) async {
    final chunkSize = (totalSize / _parallelChunks).ceil();
    final chunkFiles = <String>[];

    // إنشاء قائمة الأجزاء
    final chunks = <ChunkProgress>[];
    for (int i = 0; i < _parallelChunks; i++) {
      final start = i * chunkSize;
      final end = (i == _parallelChunks - 1) ? totalSize - 1 : (start + chunkSize - 1);
      if (start >= totalSize) break;

      chunks.add(ChunkProgress(
        index: i,
        start: start,
        end: end,
        status: ChunkStatus.pending,
      ));
    }

    // إرسال الأجزاء الأولية
    onChunksUpdate?.call(List.from(chunks));

    DateTime lastTime = DateTime.now();
    int lastTotal = 0;
    double currentSpeed = 0;

    void updateProgress() {
      if (_isCancelled[taskId] == true) return;

      final totalReceived = chunks.fold<int>(0, (sum, c) => sum + c.downloaded);
      final now = DateTime.now();
      final elapsed = now.difference(lastTime).inMilliseconds;

      if (elapsed >= 150) {
        currentSpeed = ((totalReceived - lastTotal) / elapsed) * 1000;
        lastTotal = totalReceived;
        lastTime = now;

        // تحديث الأجزاء
        onChunksUpdate?.call(List.from(chunks));
      }

      onProgress(totalReceived, totalSize, currentSpeed);
    }

    // إنشاء مهام التحميل المتوازية
    final futures = <Future<void>>[];

    for (final chunk in chunks) {
      final chunkPath = '$savePath.part${chunk.index}';
      chunkFiles.add(chunkPath);

      futures.add(_downloadChunk(
        url: url,
        savePath: chunkPath,
        start: chunk.start,
        end: chunk.end,
        chunkIndex: chunk.index,
        taskId: taskId,
        cancelToken: cancelToken,
        onChunkProgress: (received) {
          chunk.downloaded = received;
          chunk.status = ChunkStatus.downloading;
          updateProgress();
        },
        onChunkComplete: () {
          chunk.status = ChunkStatus.completed;
          onChunksUpdate?.call(List.from(chunks));
        },
        onChunkError: () {
          chunk.status = ChunkStatus.failed;
          onChunksUpdate?.call(List.from(chunks));
        },
      ));
    }

    // انتظار اكتمال جميع الأجزاء
    await Future.wait(futures);

    if (_isCancelled[taskId] == true) {
      // حذف الأجزاء عند الإلغاء
      for (final path in chunkFiles) {
        try { await File(path).delete(); } catch (_) {}
      }
      return;
    }

    // 3. تجميع الأجزاء
    await _mergeChunks(chunkFiles, savePath);
  }

  // تحميل جزء واحد
  Future<void> _downloadChunk({
    required String url,
    required String savePath,
    required int start,
    required int end,
    required int chunkIndex,
    required String taskId,
    required CancelToken cancelToken,
    required Function(int received) onChunkProgress,
    Function()? onChunkComplete,
    Function()? onChunkError,
  }) async {
    final chunkDio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(minutes: 30),
      headers: {
        'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
        'Range': 'bytes=$start-$end',
        'Accept': '*/*',
        'Accept-Encoding': 'identity',
      },
    ));

    try {
      final file = File(savePath);

      // التحقق من الاستئناف - إذا كان الجزء موجود جزئياً
      int existingSize = 0;
      if (await file.exists()) {
        existingSize = await file.length();
        if (existingSize >= (end - start + 1)) {
          // الجزء مكتمل
          onChunkProgress(end - start + 1);
          onChunkComplete?.call();
          return;
        }
      }

      // إذا كان هناك جزء موجود، استأنف منه
      final actualStart = start + existingSize;
      final sink = file.openWrite(mode: existingSize > 0 ? FileMode.append : FileMode.write);
      int received = existingSize;

      final response = await chunkDio.get<ResponseBody>(
        url,
        options: Options(
          responseType: ResponseType.stream,
          headers: existingSize > 0 ? {'Range': 'bytes=$actualStart-$end'} : null,
        ),
        cancelToken: cancelToken,
      );

      await for (final chunk in response.data!.stream) {
        if (_isCancelled[taskId] == true) {
          await sink.close();
          return;
        }

        sink.add(chunk);
        received += chunk.length;
        onChunkProgress(received);
      }

      await sink.close();
      onChunkComplete?.call();
    } catch (e) {
      onChunkError?.call();
      rethrow;
    } finally {
      chunkDio.close();
    }
  }

  // تجميع الأجزاء في ملف واحد
  Future<void> _mergeChunks(List<String> chunkPaths, String outputPath) async {
    final outputFile = File(outputPath);
    final sink = outputFile.openWrite();

    try {
      for (final chunkPath in chunkPaths) {
        final chunkFile = File(chunkPath);
        if (await chunkFile.exists()) {
          await sink.addStream(chunkFile.openRead());
          await chunkFile.delete(); // حذف الجزء بعد الدمج
        }
      }
    } finally {
      await sink.close();
    }
  }

  Future<int> pauseDownload(String taskId, int currentPosition) async {
    _isCancelled[taskId] = true;
    _cancelTokens[taskId]?.cancel('paused');
    await saveResumePosition(taskId, currentPosition);
    return currentPosition;
  }

  void cancelDownload(String taskId) {
    _isCancelled[taskId] = true;
    _cancelTokens[taskId]?.cancel('cancelled');
    clearResumePosition(taskId);
  }

  void dispose() {
    _youtube.close();
    _cancelTokens.values.forEach((t) => t.cancel());
  }
}
