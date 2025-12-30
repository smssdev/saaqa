enum DownloadStatus {
  queued,
  fetching,
  downloading,
  paused,
  completed,
  failed,
  cancelled,
}

enum DownloadType { youtube, direct }
enum MediaType { video, audio }

class DownloadTask {
  final String id;
  final String url; // رابط التحميل المباشر
  final String fileName;
  final String? thumbnailUrl;
  final DownloadType type;
  final MediaType mediaType;
  final String savePath;
  final int? totalSize;
  final String? quality;
  final String? resolution;
  final DateTime createdAt;

  // للحفاظ على الرابط الأصلي وجلب رابط جديد عند الحاجة
  final String? originalUrl; // رابط يوتيوب الأصلي
  final String? videoId; // معرف الفيديو
  final int? qualityHeight; // ارتفاع الجودة المختارة
  final bool? isAudioOnly; // هل صوت فقط

  int downloadedSize;
  DownloadStatus status;
  double progress;
  double speed;
  String? errorMessage;
  DateTime? completedAt;
  DateTime? startedAt;
  int retryCount;

  // للاستئناف
  String? tempFilePath;
  int resumePosition;

  // تتبع الأجزاء المتوازية
  List<ChunkProgress> chunks;

  DownloadTask({
    required this.id,
    required this.url,
    required this.fileName,
    this.thumbnailUrl,
    required this.type,
    this.mediaType = MediaType.video,
    required this.savePath,
    this.totalSize,
    this.quality,
    this.resolution,
    required this.createdAt,
    this.originalUrl,
    this.videoId,
    this.qualityHeight,
    this.isAudioOnly,
    this.downloadedSize = 0,
    this.status = DownloadStatus.queued,
    this.progress = 0.0,
    this.speed = 0.0,
    this.errorMessage,
    this.completedAt,
    this.startedAt,
    this.retryCount = 0,
    this.tempFilePath,
    this.resumePosition = 0,
    List<ChunkProgress>? chunks,
  }) : chunks = chunks ?? [];

  String get formattedSpeed {
    if (speed < 1024) return '${speed.toStringAsFixed(0)} B/s';
    if (speed < 1024 * 1024) return '${(speed / 1024).toStringAsFixed(1)} KB/s';
    return '${(speed / (1024 * 1024)).toStringAsFixed(2)} MB/s';
  }

  String get formattedSize {
    if (totalSize == null) return 'غير معروف';
    return _formatBytes(totalSize!);
  }

  String get formattedDownloaded => _formatBytes(downloadedSize);

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  String get remainingTime {
    if (speed <= 0 || totalSize == null) return '--:--';
    final remaining = totalSize! - downloadedSize;
    final seconds = (remaining / speed).round();
    if (seconds < 60) return '$seconds ثانية';
    if (seconds < 3600) return '${seconds ~/ 60}د ${seconds % 60}ث';
    return '${seconds ~/ 3600}س ${(seconds % 3600) ~/ 60}د';
  }

  String get statusText {
    switch (status) {
      case DownloadStatus.queued: return 'في الانتظار';
      case DownloadStatus.fetching: return 'جاري التحليل...';
      case DownloadStatus.downloading: return 'جاري التحميل ⚡';
      case DownloadStatus.paused: return 'متوقف مؤقتاً ⏸️';
      case DownloadStatus.completed: return 'مكتمل ✓';
      case DownloadStatus.failed: return 'فشل ❌';
      case DownloadStatus.cancelled: return 'ملغي';
    }
  }

  String get progressPercent => '${(progress * 100).toStringAsFixed(1)}%';
  
  bool get isActive => status == DownloadStatus.downloading || status == DownloadStatus.fetching;
  bool get canResume => status == DownloadStatus.paused || status == DownloadStatus.failed;

  DownloadTask copyWith({
    String? url,
    int? downloadedSize,
    DownloadStatus? status,
    double? progress,
    double? speed,
    String? errorMessage,
    DateTime? completedAt,
    DateTime? startedAt,
    int? retryCount,
    int? resumePosition,
    List<ChunkProgress>? chunks,
  }) {
    return DownloadTask(
      id: id,
      url: url ?? this.url,
      fileName: fileName,
      thumbnailUrl: thumbnailUrl,
      type: type,
      mediaType: mediaType,
      savePath: savePath,
      totalSize: totalSize,
      quality: quality,
      resolution: resolution,
      createdAt: createdAt,
      originalUrl: originalUrl,
      videoId: videoId,
      qualityHeight: qualityHeight,
      isAudioOnly: isAudioOnly,
      downloadedSize: downloadedSize ?? this.downloadedSize,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      speed: speed ?? this.speed,
      errorMessage: errorMessage ?? this.errorMessage,
      completedAt: completedAt ?? this.completedAt,
      startedAt: startedAt ?? this.startedAt,
      retryCount: retryCount ?? this.retryCount,
      tempFilePath: tempFilePath,
      resumePosition: resumePosition ?? this.resumePosition,
      chunks: chunks ?? this.chunks,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'url': url,
    'fileName': fileName,
    'thumbnailUrl': thumbnailUrl,
    'type': type.index,
    'mediaType': mediaType.index,
    'savePath': savePath,
    'totalSize': totalSize,
    'quality': quality,
    'resolution': resolution,
    'createdAt': createdAt.toIso8601String(),
    'originalUrl': originalUrl,
    'videoId': videoId,
    'qualityHeight': qualityHeight,
    'isAudioOnly': isAudioOnly,
    'downloadedSize': downloadedSize,
    'status': status.index,
    'progress': progress,
    'retryCount': retryCount,
    'resumePosition': resumePosition,
    'tempFilePath': tempFilePath,
    'completedAt': completedAt?.toIso8601String(),
  };

  factory DownloadTask.fromJson(Map<String, dynamic> json) => DownloadTask(
    id: json['id'],
    url: json['url'],
    fileName: json['fileName'],
    thumbnailUrl: json['thumbnailUrl'],
    type: DownloadType.values[json['type'] ?? 0],
    mediaType: MediaType.values[json['mediaType'] ?? 0],
    savePath: json['savePath'],
    totalSize: json['totalSize'],
    quality: json['quality'],
    resolution: json['resolution'],
    createdAt: DateTime.parse(json['createdAt']),
    originalUrl: json['originalUrl'],
    videoId: json['videoId'],
    qualityHeight: json['qualityHeight'],
    isAudioOnly: json['isAudioOnly'],
    downloadedSize: json['downloadedSize'] ?? 0,
    status: DownloadStatus.values[json['status'] ?? 0],
    progress: (json['progress'] ?? 0.0).toDouble(),
    retryCount: json['retryCount'] ?? 0,
    resumePosition: json['resumePosition'] ?? 0,
    tempFilePath: json['tempFilePath'],
    completedAt: json['completedAt'] != null ? DateTime.parse(json['completedAt']) : null,
  );
}

class VideoQuality {
  final String label;
  final String quality;
  final String? resolution;
  final int? size;
  final String? url;
  final String? audioUrl;
  final bool isAudioOnly;
  final String format;
  final int? bitrate;
  final int? height; // لاستخدامه لجلب رابط جديد

  VideoQuality({
    required this.label,
    required this.quality,
    this.resolution,
    this.size,
    this.url,
    this.audioUrl,
    this.isAudioOnly = false,
    this.format = 'mp4',
    this.bitrate,
    this.height,
  });

  String get formattedSize {
    if (size == null) return 'غير معروف';
    if (size! < 1024 * 1024) return '${(size! / 1024).toStringAsFixed(1)} KB';
    if (size! < 1024 * 1024 * 1024) return '${(size! / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(size! / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

class VideoInfo {
  final String id;
  final String title;
  final String? author;
  final String? thumbnailUrl;
  final Duration? duration;
  final List<VideoQuality> qualities;

  VideoInfo({
    required this.id,
    required this.title,
    this.author,
    this.thumbnailUrl,
    this.duration,
    required this.qualities,
  });

  String get formattedDuration {
    if (duration == null) return '--:--';
    final h = duration!.inHours;
    final m = duration!.inMinutes.remainder(60);
    final s = duration!.inSeconds.remainder(60);
    if (h > 0) return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
}

/// تتبع تقدم جزء واحد من التحميل المتوازي
class ChunkProgress {
  final int index;
  final int start;
  final int end;
  int downloaded;
  ChunkStatus status;

  ChunkProgress({
    required this.index,
    required this.start,
    required this.end,
    this.downloaded = 0,
    this.status = ChunkStatus.pending,
  });

  int get totalSize => end - start + 1;
  double get progress => totalSize > 0 ? downloaded / totalSize : 0;
  bool get isComplete => downloaded >= totalSize;

  Map<String, dynamic> toJson() => {
    'index': index,
    'start': start,
    'end': end,
    'downloaded': downloaded,
    'status': status.index,
  };

  factory ChunkProgress.fromJson(Map<String, dynamic> json) => ChunkProgress(
    index: json['index'],
    start: json['start'],
    end: json['end'],
    downloaded: json['downloaded'] ?? 0,
    status: ChunkStatus.values[json['status'] ?? 0],
  );
}

enum ChunkStatus { pending, downloading, completed, failed }
