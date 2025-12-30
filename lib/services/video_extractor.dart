import 'dart:convert';
import 'package:dio/dio.dart';

/// خدمة استخراج روابط الفيديو من الصفحات المضمنة
class VideoExtractor {
  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 30),
    receiveTimeout: const Duration(seconds: 30),
    followRedirects: true,
    maxRedirects: 5,
    headers: {
      'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
      'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8',
      'Accept-Language': 'en-US,en;q=0.5',
    },
  ));

  /// استخراج روابط الفيديو من صفحة
  Future<ExtractedVideo?> extractFromUrl(String url) async {
    try {
      // إضافة Referer للطلب
      final uri = Uri.parse(url);
      final response = await _dio.get(
        url,
        options: Options(
          headers: {
            'Referer': '${uri.scheme}://${uri.host}/',
          },
        ),
      );
      final html = response.data.toString();

      ExtractedVideo? video;

      // 1. CDN المعروفة (turkvearab, cdnz.online)
      video ??= _extractFromKnownCDN(html, url);

      // 2. فك تشفير Packed JavaScript
      video ??= _extractFromPackedJS(html, url);

      // 3. Base64 encoded sources
      video ??= _extractFromBase64(html, url);

      // 4. JWPlayer
      video ??= _extractJWPlayer(html, url);

      // 5. روابط مباشرة
      video ??= _extractDirectLinks(html, url);

      // 6. HLS patterns
      video ??= _extractHLS(html, url);

      // 7. Video tags
      video ??= _extractFromVideoTags(html, url);

      return video;
    } catch (e) {
      print('VideoExtractor error: $e');
      return null;
    }
  }

  /// استخراج من CDN المعروفة
  ExtractedVideo? _extractFromKnownCDN(String html, String pageUrl) {
    // turkvearab CDN patterns
    final cdnPatterns = [
      RegExp(r'https?://[a-z0-9\-]+\.cdnz\.online[^\s"<>\\\)]+'),
      RegExp(r'https?://[a-z0-9\-]+\.turkvearab\.com[^\s"<>\\\)]+\.(?:mp4|m3u8)[^\s"<>\\\)]*'),
      RegExp(r'https?://[a-z0-9\-]+\.trkarb[^\s"<>\\\)]+\.(?:mp4|m3u8)[^\s"<>\\\)]*'),
      RegExp(r'https?://[a-z0-9\-]+\.cdntrk[^\s"<>\\\)]+\.(?:mp4|m3u8)[^\s"<>\\\)]*'),
    ];

    for (final pattern in cdnPatterns) {
      final matches = pattern.allMatches(html);
      for (final match in matches) {
        var url = match.group(0)!;
        url = _cleanUrl(url);
        if (_isValidVideoUrl(url)) {
          return ExtractedVideo(
            url: url,
            type: url.contains('.m3u8') ? ExtractedVideoType.hls : ExtractedVideoType.direct,
            title: _extractTitle(html),
            thumbnail: _extractThumbnail(html, pageUrl),
          );
        }
      }
    }
    return null;
  }

  /// فك تشفير Packed JavaScript (eval(function(p,a,c,k,e,d)...))
  ExtractedVideo? _extractFromPackedJS(String html, String pageUrl) {
    // البحث عن packed JavaScript
    final packedPattern = RegExp(
      r"eval\(function\(p,a,c,k,e,(?:d|r)\)\{.*?\}\.split\('\|'\)\)\)",
      dotAll: true,
    );

    final matches = packedPattern.allMatches(html);
    for (final match in matches) {
      final packed = match.group(0)!;
      final unpacked = _unpackJS(packed);
      if (unpacked != null) {
        // البحث عن روابط الفيديو في الكود المُفكك
        final video = _extractFromUnpacked(unpacked, pageUrl);
        if (video != null) return video;
      }
    }
    return null;
  }

  /// فك تشفير JavaScript المضغوط
  String? _unpackJS(String packed) {
    try {
      // استخراج المعلمات من الدالة المضغوطة
      // eval(function(p,a,c,k,e,d){...}('payload',radix,count,keywords.split('|')))

      final paramsMatch = RegExp(
        r"\}\('([^']+)',(\d+),(\d+),'([^']+)'\.split\('\|'\)\)\)",
      ).firstMatch(packed);

      if (paramsMatch == null) return null;

      String payload = paramsMatch.group(1)!;
      final radix = int.parse(paramsMatch.group(2)!);
      final keywords = paramsMatch.group(4)!.split('|');

      // استبدال المتغيرات بالكلمات المفتاحية
      String result = payload;
      for (int i = keywords.length - 1; i >= 0; i--) {
        if (keywords[i].isNotEmpty) {
          final key = _intToBase(i, radix);
          result = result.replaceAll(RegExp('\\b$key\\b'), keywords[i]);
        }
      }

      return result;
    } catch (e) {
      return null;
    }
  }

  /// تحويل رقم لنظام أساس معين
  String _intToBase(int num, int radix) {
    if (radix <= 36) {
      return num.toRadixString(radix);
    }
    // للأساس الأكبر من 36
    const chars = '0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';
    if (num < radix) {
      return chars[num];
    }
    return _intToBase(num ~/ radix, radix) + chars[num % radix];
  }

  /// استخراج الفيديو من الكود المُفكك
  ExtractedVideo? _extractFromUnpacked(String unpacked, String pageUrl) {
    // البحث عن روابط الفيديو
    final patterns = [
      RegExp(r'file\s*:\s*"([^"]+)"'),
      RegExp(r'source\s*:\s*"([^"]+)"'),
      RegExp(r'src\s*:\s*"([^"]+)"'),
      RegExp(r'sources\s*:\s*\[\s*\{\s*file\s*:\s*"([^"]+)"'),
      RegExp(r'https?://[^\s"<>\\]+\.(?:mp4|m3u8)[^\s"<>\\]*'),
    ];

    for (final pattern in patterns) {
      final matches = pattern.allMatches(unpacked);
      for (final match in matches) {
        var url = match.groupCount > 0 ? match.group(1)! : match.group(0)!;
        url = _cleanUrl(url);
        if (_isValidVideoUrl(url)) {
          return ExtractedVideo(
            url: _resolveUrl(url, pageUrl),
            type: url.contains('.m3u8') ? ExtractedVideoType.hls : ExtractedVideoType.direct,
            title: _extractTitle(unpacked) ?? 'فيديو',
            thumbnail: _extractThumbnail(unpacked, pageUrl),
          );
        }
      }
    }
    return null;
  }

  /// استخراج من Base64
  ExtractedVideo? _extractFromBase64(String html, String pageUrl) {
    // البحث عن سلاسل Base64 التي قد تحتوي على روابط
    final base64Pattern = RegExp(r'atob\(["\']([A-Za-z0-9+/=]+)["\']\)');
    final matches = base64Pattern.allMatches(html);

    for (final match in matches) {
      try {
        final decoded = utf8.decode(base64.decode(match.group(1)!));
        if (decoded.contains('.mp4') || decoded.contains('.m3u8')) {
          final url = _cleanUrl(decoded);
          if (_isValidVideoUrl(url)) {
            return ExtractedVideo(
              url: _resolveUrl(url, pageUrl),
              type: url.contains('.m3u8') ? ExtractedVideoType.hls : ExtractedVideoType.direct,
              title: _extractTitle(html),
              thumbnail: _extractThumbnail(html, pageUrl),
            );
          }
        }
      } catch (_) {}
    }

    // البحث عن متغيرات تحتوي على Base64
    final varPattern = RegExp(r'(?:var|let|const)\s+\w+\s*=\s*["\']([A-Za-z0-9+/=]{50,})["\']');
    final varMatches = varPattern.allMatches(html);

    for (final match in varMatches) {
      try {
        final decoded = utf8.decode(base64.decode(match.group(1)!));
        if (decoded.contains('http') && (decoded.contains('.mp4') || decoded.contains('.m3u8'))) {
          final urlMatch = RegExp(r'https?://[^\s"<>]+\.(?:mp4|m3u8)[^\s"<>]*').firstMatch(decoded);
          if (urlMatch != null) {
            final url = _cleanUrl(urlMatch.group(0)!);
            return ExtractedVideo(
              url: url,
              type: url.contains('.m3u8') ? ExtractedVideoType.hls : ExtractedVideoType.direct,
              title: _extractTitle(html),
              thumbnail: _extractThumbnail(html, pageUrl),
            );
          }
        }
      } catch (_) {}
    }

    return null;
  }

  /// استخراج من علامات video
  ExtractedVideo? _extractFromVideoTags(String html, String pageUrl) {
    // <video> src
    final videoSrcPattern = RegExp(r'<video[^>]*\ssrc=["\']([^"\']+)["\']', caseSensitive: false);
    final videoMatch = videoSrcPattern.firstMatch(html);
    if (videoMatch != null) {
      final url = _cleanUrl(videoMatch.group(1)!);
      if (_isValidVideoUrl(url)) {
        return ExtractedVideo(
          url: _resolveUrl(url, pageUrl),
          type: url.contains('.m3u8') ? ExtractedVideoType.hls : ExtractedVideoType.direct,
          title: _extractTitle(html),
          thumbnail: _extractThumbnail(html, pageUrl),
        );
      }
    }

    // <source> tags
    final sourcePattern = RegExp(r'<source[^>]*\ssrc=["\']([^"\']+)["\'][^>]*type=["\']video/', caseSensitive: false);
    final sourceMatch = sourcePattern.firstMatch(html);
    if (sourceMatch != null) {
      final url = _cleanUrl(sourceMatch.group(1)!);
      if (_isValidVideoUrl(url)) {
        return ExtractedVideo(
          url: _resolveUrl(url, pageUrl),
          type: url.contains('.m3u8') ? ExtractedVideoType.hls : ExtractedVideoType.direct,
          title: _extractTitle(html),
          thumbnail: _extractThumbnail(html, pageUrl),
        );
      }
    }

    return null;
  }

  /// استخراج روابط مباشرة
  ExtractedVideo? _extractDirectLinks(String html, String pageUrl) {
    // البحث عن روابط mp4
    final mp4Pattern = RegExp(r'https?://[^\s"<>\\]+\.mp4(?:\?[^\s"<>\\]*)?');
    final mp4Matches = mp4Pattern.allMatches(html);
    for (final match in mp4Matches) {
      var url = match.group(0)!;
      url = _cleanUrl(url);
      if (_isValidVideoUrl(url)) {
        return ExtractedVideo(
          url: url,
          type: ExtractedVideoType.direct,
          title: _extractTitle(html),
          thumbnail: _extractThumbnail(html, pageUrl),
        );
      }
    }

    // البحث عن روابط m3u8
    final m3u8Pattern = RegExp(r'https?://[^\s"<>\\]+\.m3u8(?:\?[^\s"<>\\]*)?');
    final m3u8Match = m3u8Pattern.firstMatch(html);
    if (m3u8Match != null) {
      final url = _cleanUrl(m3u8Match.group(0)!);
      return ExtractedVideo(
        url: url,
        type: ExtractedVideoType.hls,
        title: _extractTitle(html),
        thumbnail: _extractThumbnail(html, pageUrl),
      );
    }

    return null;
  }

  /// استخراج من JWPlayer
  ExtractedVideo? _extractJWPlayer(String html, String pageUrl) {
    // أنماط JWPlayer المختلفة
    final patterns = [
      RegExp(r'file\s*:\s*"([^"]+)"'),
      RegExp(r"file\s*:\s*'([^']+)'"),
      RegExp(r'sources\s*:\s*\[\s*\{\s*file\s*:\s*"([^"]+)"'),
      RegExp(r'"file"\s*:\s*"([^"]+)"'),
      RegExp(r'source\s*:\s*"([^"]+)"'),
      RegExp(r'setup\s*\(\s*\{\s*[^}]*file\s*:\s*"([^"]+)"'),
    ];

    for (final pattern in patterns) {
      final matches = pattern.allMatches(html);
      for (final match in matches) {
        var url = match.group(1)!;
        url = _cleanUrl(url);
        if (_isValidVideoUrl(url)) {
          return ExtractedVideo(
            url: _resolveUrl(url, pageUrl),
            type: url.contains('.m3u8') ? ExtractedVideoType.hls : ExtractedVideoType.direct,
            title: _extractTitle(html),
            thumbnail: _extractThumbnail(html, pageUrl),
          );
        }
      }
    }

    return null;
  }

  /// استخراج HLS
  ExtractedVideo? _extractHLS(String html, String pageUrl) {
    // hls:// أو hls2:// pattern
    final hlsPattern = RegExp(r'hls2?://([^\s"<>\\]+)');
    final hlsMatch = hlsPattern.firstMatch(html);
    if (hlsMatch != null) {
      final hlsUrl = 'https://${hlsMatch.group(1)}';
      return ExtractedVideo(
        url: hlsUrl,
        type: ExtractedVideoType.hls,
        title: _extractTitle(html),
        thumbnail: _extractThumbnail(html, pageUrl),
      );
    }

    return null;
  }

  /// تنظيف الرابط
  String _cleanUrl(String url) {
    // إزالة escape characters
    url = url.replaceAll(r'\/', '/');
    url = url.replaceAll(r'\"', '"');
    url = url.replaceAll(r"\'", "'");

    // إزالة أي أحرف زائدة في النهاية
    url = url.replaceAll(RegExp(r'["\'\s<>\\]+$'), '');

    return url.trim();
  }

  /// التحقق من صلاحية رابط الفيديو
  bool _isValidVideoUrl(String url) {
    if (!url.startsWith('http')) return false;
    if (url.contains('thumb') || url.contains('poster') || url.contains('preview')) return false;
    if (url.contains('.jpg') || url.contains('.png') || url.contains('.gif')) return false;
    if (url.contains('.mp4') || url.contains('.m3u8') || url.contains('.webm')) return true;
    // CDN URLs
    if (url.contains('cdnz.online') || url.contains('turkvearab') || url.contains('trkarb')) return true;
    return false;
  }

  /// استخراج عنوان الصفحة
  String? _extractTitle(String html) {
    final titlePattern = RegExp(r'<title>([^<]+)</title>', caseSensitive: false);
    final match = titlePattern.firstMatch(html);
    if (match != null) {
      return match.group(1)!
          .replaceAll(RegExp(r'\s*[-|]\s*.*$'), '')
          .replaceAll(RegExp(r'<[^>]+>'), '')
          .trim();
    }
    return null;
  }

  /// استخراج الصورة المصغرة
  String? _extractThumbnail(String html, String pageUrl) {
    final patterns = [
      RegExp(r'image\s*:\s*"([^"]+)"'),
      RegExp(r"image\s*:\s*'([^']+)'"),
      RegExp(r'poster\s*:\s*"([^"]+)"'),
      RegExp(r'poster=["\']([^"\']+)["\']'),
      RegExp(r'og:image[^>]+content="([^"]+)"'),
      RegExp(r'property="og:image"\s+content="([^"]+)"'),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(html);
      if (match != null) {
        return _resolveUrl(match.group(1)!, pageUrl);
      }
    }

    return null;
  }

  /// تحويل الرابط النسبي إلى مطلق
  String _resolveUrl(String url, String pageUrl) {
    if (url.startsWith('http')) return url;
    if (url.startsWith('//')) return 'https:$url';

    final pageUri = Uri.parse(pageUrl);
    if (url.startsWith('/')) {
      return '${pageUri.scheme}://${pageUri.host}$url';
    }

    final basePath = pageUri.path.substring(0, pageUri.path.lastIndexOf('/') + 1);
    return '${pageUri.scheme}://${pageUri.host}$basePath$url';
  }

  void dispose() {
    _dio.close();
  }
}

/// نتيجة الاستخراج
class ExtractedVideo {
  final String url;
  final ExtractedVideoType type;
  final String? title;
  final String? thumbnail;

  ExtractedVideo({
    required this.url,
    required this.type,
    this.title,
    this.thumbnail,
  });

  @override
  String toString() => 'ExtractedVideo(url: $url, type: $type, title: $title)';
}

/// نوع الفيديو المستخرج
enum ExtractedVideoType {
  direct,  // mp4, webm
  hls,     // m3u8
}
