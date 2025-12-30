import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:iconsax/iconsax.dart';
import 'package:open_file/open_file.dart';
import '../models/download_task.dart';
import '../theme/app_theme.dart';
import 'chunk_visualizer.dart';

class DownloadCard extends StatelessWidget {
  final DownloadTask task;
  final VoidCallback? onPause;
  final VoidCallback? onResume;
  final VoidCallback? onCancel;
  final VoidCallback? onRetry;
  final VoidCallback? onDelete;

  const DownloadCard({
    super.key,
    required this.task,
    this.onPause,
    this.onResume,
    this.onCancel,
    this.onRetry,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppTheme.surfaceDark, AppTheme.cardDark.withOpacity(0.8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _getBorderColor().withOpacity(0.3),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: _getBorderColor().withOpacity(0.1),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: task.status == DownloadStatus.completed 
              ? () => OpenFile.open(task.savePath)
              : null,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(),
                if (task.status == DownloadStatus.downloading || task.status == DownloadStatus.paused) ...[
                  const SizedBox(height: 16),
                  _buildProgress(),
                ],
                if (task.status == DownloadStatus.failed && task.errorMessage != null) ...[
                  const SizedBox(height: 12),
                  _buildError(),
                ],
              ],
            ),
          ),
        ),
      ),
    ).animate().fadeIn(duration: 300.ms).slideX(begin: 0.05);
  }

  Widget _buildHeader() {
    return Row(
      children: [
        // الصورة المصغرة
        _buildThumbnail(),
        const SizedBox(width: 14),
        
        // المعلومات
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                task.fileName,
                style: GoogleFonts.cairo(
                  color: AppTheme.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _buildStatusBadge(),
                  if (task.quality != null) ...[
                    const SizedBox(width: 8),
                    _buildQualityBadge(),
                  ],
                ],
              ),
            ],
          ),
        ),
        
        // الأزرار
        _buildActions(),
      ],
    );
  }

  Widget _buildThumbnail() {
    return Container(
      width: 65,
      height: 65,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: task.thumbnailUrl == null ? AppTheme.primaryGradient : null,
        image: task.thumbnailUrl != null
            ? DecorationImage(
                image: NetworkImage(task.thumbnailUrl!),
                fit: BoxFit.cover,
              )
            : null,
      ),
      child: Stack(
        children: [
          if (task.thumbnailUrl == null)
            Center(
              child: Icon(
                task.mediaType == MediaType.audio ? Iconsax.music : Iconsax.video,
                color: Colors.white,
                size: 28,
              ),
            ),
          
          if (task.status == DownloadStatus.downloading)
            Container(
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                child: SizedBox(
                  width: 30,
                  height: 30,
                  child: CircularProgressIndicator(
                    value: task.progress,
                    strokeWidth: 3,
                    color: AppTheme.accentYellow,
                    backgroundColor: Colors.white24,
                  ),
                ),
              ),
            ),
            
          // أيقونة الصوت
          if (task.mediaType == MediaType.audio)
            Positioned(
              top: 4,
              right: 4,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Icon(Iconsax.music, color: Colors.white, size: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: _getStatusColor().withOpacity(0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _getStatusColor().withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (task.status == DownloadStatus.downloading)
            Icon(Iconsax.arrow_down_2, color: _getStatusColor(), size: 12)
          else if (task.status == DownloadStatus.paused)
            Icon(Iconsax.pause, color: _getStatusColor(), size: 12)
          else if (task.status == DownloadStatus.completed)
            Icon(Iconsax.tick_circle, color: _getStatusColor(), size: 12)
          else if (task.status == DownloadStatus.failed)
            Icon(Iconsax.close_circle, color: _getStatusColor(), size: 12),
          const SizedBox(width: 4),
          Text(
            task.status == DownloadStatus.downloading 
                ? task.formattedSpeed 
                : task.status == DownloadStatus.paused && task.resumePosition > 0
                    ? 'متوقف (${task.progressPercent})'
                    : task.statusText,
            style: GoogleFonts.cairo(
              color: _getStatusColor(),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          // إظهار أيقونة الاستئناف
          if (task.canResume && task.resumePosition > 0) ...[
            const SizedBox(width: 4),
            Icon(Iconsax.play_circle, color: AppTheme.successColor, size: 12),
          ],
        ],
      ),
    );
  }

  Widget _buildQualityBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        task.quality!,
        style: GoogleFonts.cairo(
          color: AppTheme.textMuted,
          fontSize: 10,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Widget _buildProgress() {
    return Column(
      children: [
        // عرض الأجزاء إذا كانت موجودة
        if (task.chunks.isNotEmpty) ...[
          ChunkVisualizer(
            chunks: task.chunks,
            totalSize: task.totalSize ?? 1,
          ),
          const SizedBox(height: 8),
          // معلومات الأجزاء
          Row(
            children: [
              const Icon(Icons.segment, color: AppTheme.accentYellow, size: 14),
              const SizedBox(width: 4),
              Text(
                '${task.chunks.where((c) => c.status == ChunkStatus.completed).length}/${task.chunks.length} جزء',
                style: GoogleFonts.cairo(color: AppTheme.textMuted, fontSize: 10),
              ),
              const Spacer(),
              Text(
                task.formattedSpeed,
                style: GoogleFonts.cairo(
                  color: AppTheme.successColor,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ] else ...[
          // شريط التقدم العادي
          Stack(
            children: [
              Container(
                height: 8,
                decoration: BoxDecoration(
                  color: AppTheme.cardDark,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                height: 8,
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: task.progress.clamp(0.0, 1.0),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: task.status == DownloadStatus.paused
                          ? const LinearGradient(colors: [AppTheme.warningColor, AppTheme.accentOrange])
                          : AppTheme.downloadGradient,
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: [
                        BoxShadow(
                          color: (task.status == DownloadStatus.paused
                              ? AppTheme.warningColor
                              : AppTheme.electricBlue).withOpacity(0.5),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
        ],

        // الإحصائيات
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '${task.formattedDownloaded} / ${task.formattedSize}',
              style: GoogleFonts.cairo(color: AppTheme.textSecondary, fontSize: 12),
            ),
            Text(
              task.progressPercent,
              style: GoogleFonts.cairo(
                color: AppTheme.primaryLight,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            Row(
              children: [
                const Icon(Iconsax.timer_1, color: AppTheme.textMuted, size: 14),
                const SizedBox(width: 4),
                Text(
                  task.remainingTime,
                  style: GoogleFonts.cairo(color: AppTheme.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildError() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.errorColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.errorColor.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          const Icon(Iconsax.warning_2, color: AppTheme.errorColor, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              task.errorMessage!,
              style: GoogleFonts.cairo(color: AppTheme.errorColor, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActions() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (task.status == DownloadStatus.downloading) ...[
          _ActionButton(icon: Iconsax.pause, color: AppTheme.warningColor, onTap: onPause, tooltip: 'إيقاف مؤقت'),
          const SizedBox(width: 6),
          _ActionButton(icon: Iconsax.close_circle, color: AppTheme.errorColor, onTap: onCancel, tooltip: 'إلغاء'),
        ] else if (task.status == DownloadStatus.paused) ...[
          // زر الاستئناف مميز
          Container(
            decoration: BoxDecoration(
              gradient: AppTheme.successGradient,
              borderRadius: BorderRadius.circular(10),
              boxShadow: [BoxShadow(color: AppTheme.successColor.withOpacity(0.4), blurRadius: 8)],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onResume,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Iconsax.play, color: Colors.white, size: 18),
                      const SizedBox(width: 4),
                      Text('استئناف', style: GoogleFonts.cairo(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          _ActionButton(icon: Iconsax.close_circle, color: AppTheme.errorColor, onTap: onCancel, tooltip: 'إلغاء'),
        ] else if (task.status == DownloadStatus.failed) ...[
          // زر إعادة المحاولة مع استئناف
          if (task.resumePosition > 0)
            Container(
              decoration: BoxDecoration(
                gradient: AppTheme.primaryGradient,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onRetry,
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Iconsax.play, color: Colors.white, size: 18),
                        const SizedBox(width: 4),
                        Text('استئناف', style: GoogleFonts.cairo(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ),
              ),
            )
          else
            _ActionButton(icon: Iconsax.refresh, color: AppTheme.primaryColor, onTap: onRetry, tooltip: 'إعادة'),
          const SizedBox(width: 6),
          _ActionButton(icon: Iconsax.trash, color: AppTheme.errorColor, onTap: onDelete, tooltip: 'حذف'),
        ] else if (task.status == DownloadStatus.completed) ...[
          _ActionButton(icon: Iconsax.folder_open, color: AppTheme.successColor, onTap: () => OpenFile.open(task.savePath), tooltip: 'فتح'),
          const SizedBox(width: 6),
          _ActionButton(icon: Iconsax.trash, color: AppTheme.errorColor, onTap: onDelete, tooltip: 'حذف'),
        ] else ...[
          _ActionButton(icon: Iconsax.trash, color: AppTheme.errorColor, onTap: onDelete, tooltip: 'حذف'),
        ],
      ],
    );
  }

  Color _getStatusColor() {
    switch (task.status) {
      case DownloadStatus.downloading: return AppTheme.electricBlue;
      case DownloadStatus.paused: return AppTheme.warningColor;
      case DownloadStatus.completed: return AppTheme.successColor;
      case DownloadStatus.failed: return AppTheme.errorColor;
      case DownloadStatus.queued: return AppTheme.textMuted;
      default: return AppTheme.textMuted;
    }
  }

  Color _getBorderColor() {
    switch (task.status) {
      case DownloadStatus.downloading: return AppTheme.electricBlue;
      case DownloadStatus.paused: return AppTheme.warningColor;
      case DownloadStatus.completed: return AppTheme.successColor;
      case DownloadStatus.failed: return AppTheme.errorColor;
      default: return AppTheme.cardDark;
    }
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  final String? tooltip;

  const _ActionButton({required this.icon, required this.color, this.onTap, this.tooltip});

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: color.withOpacity(0.15),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(icon, color: color, size: 20),
        ),
      ),
    );
    
    if (tooltip != null) {
      return Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}
