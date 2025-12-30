import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/download_task.dart';
import '../theme/app_theme.dart';

/// مُصوّر الأجزاء المتوازية - مثل IDM
class ChunkVisualizer extends StatelessWidget {
  final List<ChunkProgress> chunks;
  final int totalSize;
  final bool expanded;

  const ChunkVisualizer({
    super.key,
    required this.chunks,
    required this.totalSize,
    this.expanded = false,
  });

  @override
  Widget build(BuildContext context) {
    if (chunks.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // شريط الأجزاء المُصغّر
        _buildMiniChunksBar(),

        if (expanded) ...[
          const SizedBox(height: 12),
          // قائمة تفاصيل الأجزاء
          _buildChunksList(),
        ],
      ],
    );
  }

  Widget _buildMiniChunksBar() {
    // تجميع الأجزاء في مجموعات لعرض أفضل إذا كانت كثيرة
    final displayChunks = chunks.length > 64 ? _groupChunks(chunks, 64) : chunks;

    return Container(
      height: 24,
      decoration: BoxDecoration(
        color: AppTheme.backgroundDark,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppTheme.cardDark),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: Row(
          children: displayChunks.map((chunk) {
            final widthFactor = chunk.totalSize / totalSize;
            return Expanded(
              flex: (widthFactor * 1000).round().clamp(1, 1000),
              child: _ChunkCell(chunk: chunk),
            );
          }).toList(),
        ),
      ),
    );
  }

  /// تجميع الأجزاء الكثيرة في مجموعات أصغر للعرض
  List<ChunkProgress> _groupChunks(List<ChunkProgress> originalChunks, int maxGroups) {
    final groupSize = (originalChunks.length / maxGroups).ceil();
    final groupedChunks = <ChunkProgress>[];

    for (int i = 0; i < maxGroups; i++) {
      final startIdx = i * groupSize;
      if (startIdx >= originalChunks.length) break;

      final endIdx = (startIdx + groupSize).clamp(0, originalChunks.length);
      final group = originalChunks.sublist(startIdx, endIdx);

      // حساب إجمالي المجموعة
      int groupDownloaded = 0;
      int groupTotal = 0;
      ChunkStatus groupStatus = ChunkStatus.pending;
      int completedCount = 0;
      int downloadingCount = 0;
      int failedCount = 0;

      for (final chunk in group) {
        groupDownloaded += chunk.downloaded;
        groupTotal += chunk.totalSize;
        if (chunk.status == ChunkStatus.completed) completedCount++;
        if (chunk.status == ChunkStatus.downloading) downloadingCount++;
        if (chunk.status == ChunkStatus.failed) failedCount++;
      }

      // تحديد حالة المجموعة
      if (completedCount == group.length) {
        groupStatus = ChunkStatus.completed;
      } else if (downloadingCount > 0) {
        groupStatus = ChunkStatus.downloading;
      } else if (failedCount > 0) {
        groupStatus = ChunkStatus.failed;
      }

      groupedChunks.add(ChunkProgress(
        index: i,
        start: group.first.start,
        end: group.last.end,
        downloaded: groupDownloaded,
        status: groupStatus,
      ));
    }

    return groupedChunks;
  }

  Widget _buildChunksList() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceDark,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.cardDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.segment, color: AppTheme.accentYellow, size: 16),
              const SizedBox(width: 8),
              Text(
                '${chunks.length} جزء متوازي',
                style: GoogleFonts.cairo(
                  color: AppTheme.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              Text(
                '${_completedChunks()}/${chunks.length} مكتمل',
                style: GoogleFonts.cairo(
                  color: AppTheme.successColor,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // شبكة الأجزاء
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: chunks.map((chunk) => _ChunkBadge(chunk: chunk)).toList(),
          ),
        ],
      ),
    );
  }

  int _completedChunks() {
    return chunks.where((c) => c.status == ChunkStatus.completed).length;
  }
}

class _ChunkCell extends StatelessWidget {
  final ChunkProgress chunk;

  const _ChunkCell({required this.chunk});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 0.5),
      child: Stack(
        children: [
          // الخلفية
          Container(color: _backgroundColor),
          // شريط التقدم
          FractionallySizedBox(
            widthFactor: chunk.progress.clamp(0, 1),
            child: Container(color: _progressColor),
          ),
        ],
      ),
    );
  }

  Color get _backgroundColor {
    switch (chunk.status) {
      case ChunkStatus.completed:
        return AppTheme.successColor.withOpacity(0.3);
      case ChunkStatus.downloading:
        return AppTheme.primaryColor.withOpacity(0.2);
      case ChunkStatus.failed:
        return AppTheme.errorColor.withOpacity(0.3);
      case ChunkStatus.pending:
        return AppTheme.cardDark;
    }
  }

  Color get _progressColor {
    switch (chunk.status) {
      case ChunkStatus.completed:
        return AppTheme.successColor;
      case ChunkStatus.downloading:
        return AppTheme.primaryColor;
      case ChunkStatus.failed:
        return AppTheme.errorColor;
      case ChunkStatus.pending:
        return AppTheme.cardDark;
    }
  }
}

class _ChunkBadge extends StatelessWidget {
  final ChunkProgress chunk;

  const _ChunkBadge({required this.chunk});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: _tooltipMessage,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: _backgroundColor,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: _borderColor, width: 1.5),
        ),
        child: Stack(
          children: [
            // شريط التقدم
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: FractionallySizedBox(
                  heightFactor: chunk.progress.clamp(0, 1),
                  child: Container(color: _progressColor.withOpacity(0.5)),
                ),
              ),
            ),
            // رقم الجزء
            Center(
              child: Text(
                '${chunk.index + 1}',
                style: GoogleFonts.cairo(
                  color: _textColor,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            // أيقونة الحالة
            if (chunk.status == ChunkStatus.completed)
              const Positioned(
                right: 2,
                top: 2,
                child: Icon(Icons.check, color: AppTheme.successColor, size: 10),
              ),
            if (chunk.status == ChunkStatus.downloading)
              Positioned(
                right: 2,
                top: 2,
                child: SizedBox(
                  width: 8,
                  height: 8,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.5,
                    value: chunk.progress,
                    color: AppTheme.accentYellow,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String get _tooltipMessage {
    final sizeKB = (chunk.totalSize / 1024).toStringAsFixed(1);
    final downloadedKB = (chunk.downloaded / 1024).toStringAsFixed(1);
    final percent = (chunk.progress * 100).toStringAsFixed(1);
    return 'جزء ${chunk.index + 1}\n$downloadedKB / $sizeKB KB\n$percent%';
  }

  Color get _backgroundColor {
    switch (chunk.status) {
      case ChunkStatus.completed:
        return AppTheme.successColor.withOpacity(0.15);
      case ChunkStatus.downloading:
        return AppTheme.primaryColor.withOpacity(0.15);
      case ChunkStatus.failed:
        return AppTheme.errorColor.withOpacity(0.15);
      case ChunkStatus.pending:
        return AppTheme.cardDark;
    }
  }

  Color get _borderColor {
    switch (chunk.status) {
      case ChunkStatus.completed:
        return AppTheme.successColor;
      case ChunkStatus.downloading:
        return AppTheme.accentYellow;
      case ChunkStatus.failed:
        return AppTheme.errorColor;
      case ChunkStatus.pending:
        return AppTheme.textMuted.withOpacity(0.3);
    }
  }

  Color get _progressColor {
    switch (chunk.status) {
      case ChunkStatus.completed:
        return AppTheme.successColor;
      case ChunkStatus.downloading:
        return AppTheme.primaryColor;
      case ChunkStatus.failed:
        return AppTheme.errorColor;
      case ChunkStatus.pending:
        return AppTheme.textMuted;
    }
  }

  Color get _textColor {
    switch (chunk.status) {
      case ChunkStatus.completed:
        return AppTheme.successColor;
      case ChunkStatus.downloading:
        return AppTheme.accentYellow;
      case ChunkStatus.failed:
        return AppTheme.errorColor;
      case ChunkStatus.pending:
        return AppTheme.textMuted;
    }
  }
}
