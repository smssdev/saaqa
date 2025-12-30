import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:iconsax/iconsax.dart';
import '../models/download_task.dart';
import '../theme/app_theme.dart';

class QualitySelector extends StatefulWidget {
  final VideoInfo videoInfo;

  const QualitySelector({super.key, required this.videoInfo});

  static Future<VideoQuality?> show(BuildContext context, VideoInfo info) {
    return showModalBottomSheet<VideoQuality>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => QualitySelector(videoInfo: info),
    );
  }

  @override
  State<QualitySelector> createState() => _QualitySelectorState();
}

class _QualitySelectorState extends State<QualitySelector> {
  int? _selectedIndex;
  bool _showAudioOnly = false;

  List<VideoQuality> get _filteredQualities {
    return widget.videoInfo.qualities
        .where((q) => _showAudioOnly ? q.isAudioOnly : !q.isAudioOnly)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceDark,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // المقبض
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 50,
            height: 5,
            decoration: BoxDecoration(
              color: AppTheme.cardDark,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          
          // معلومات الفيديو
          _buildVideoInfo(),
          
          // تبديل فيديو/صوت
          _buildToggle(),
          
          // قائمة الجودات
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _filteredQualities.length,
              itemBuilder: (_, i) => _buildQualityItem(i, _filteredQualities[i]),
            ),
          ),
          
          // زر التحميل
          _buildDownloadButton(),
        ],
      ),
    );
  }

  Widget _buildVideoInfo() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          // الصورة المصغرة
          if (widget.videoInfo.thumbnailUrl != null)
            Container(
              width: 100,
              height: 70,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                image: DecorationImage(
                  image: NetworkImage(widget.videoInfo.thumbnailUrl!),
                  fit: BoxFit.cover,
                ),
              ),
              child: Align(
                alignment: Alignment.bottomRight,
                child: Container(
                  margin: const EdgeInsets.all(4),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black87,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    widget.videoInfo.formattedDuration,
                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ).animate().fadeIn().scale(begin: const Offset(0.95, 0.95))
          else
            Container(
              width: 100,
              height: 70,
              decoration: BoxDecoration(
                gradient: AppTheme.primaryGradient,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Iconsax.video, color: Colors.white, size: 30),
            ),
          
          const SizedBox(width: 14),
          
          // العنوان
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.videoInfo.title,
                  style: GoogleFonts.cairo(
                    color: AppTheme.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (widget.videoInfo.author != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    widget.videoInfo.author!,
                    style: GoogleFonts.cairo(color: AppTheme.textMuted, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToggle() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ToggleButton(
              icon: Iconsax.video,
              label: 'فيديو 🎬',
              isSelected: !_showAudioOnly,
              onTap: () => setState(() { _showAudioOnly = false; _selectedIndex = null; }),
            ),
          ),
          Expanded(
            child: _ToggleButton(
              icon: Iconsax.music,
              label: 'صوت 🎵',
              isSelected: _showAudioOnly,
              onTap: () => setState(() { _showAudioOnly = true; _selectedIndex = null; }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQualityItem(int index, VideoQuality quality) {
    final isSelected = _selectedIndex == index;
    
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: isSelected 
            ? AppTheme.primaryColor.withOpacity(0.15) 
            : AppTheme.cardDark.withOpacity(0.5),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: () => setState(() => _selectedIndex = index),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isSelected ? AppTheme.primaryColor : Colors.transparent,
                width: 2,
              ),
            ),
            child: Row(
              children: [
                // أيقونة
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: (quality.isAudioOnly ? AppTheme.accentOrange : AppTheme.primaryColor)
                        .withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    quality.isAudioOnly ? Iconsax.music : Iconsax.video,
                    color: quality.isAudioOnly ? AppTheme.accentOrange : AppTheme.primaryColor,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                
                // المعلومات
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        quality.label,
                        style: GoogleFonts.cairo(
                          color: isSelected ? AppTheme.primaryLight : AppTheme.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        quality.formattedSize,
                        style: GoogleFonts.cairo(color: AppTheme.textMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                
                // علامة الاختيار
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isSelected ? AppTheme.primaryColor : Colors.transparent,
                    border: Border.all(
                      color: isSelected ? AppTheme.primaryColor : AppTheme.textMuted,
                      width: 2,
                    ),
                  ),
                  child: isSelected 
                      ? const Icon(Icons.check, color: Colors.white, size: 16) 
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    ).animate(delay: Duration(milliseconds: 50 * index))
      .fadeIn(duration: 200.ms)
      .slideX(begin: 0.05);
  }

  Widget _buildDownloadButton() {
    final hasSelection = _selectedIndex != null;
    
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: SizedBox(
          width: double.infinity,
          child: Container(
            decoration: BoxDecoration(
              gradient: hasSelection ? AppTheme.lightningGradient : null,
              color: hasSelection ? null : AppTheme.cardDark,
              borderRadius: BorderRadius.circular(16),
              boxShadow: hasSelection ? [
                BoxShadow(
                  color: AppTheme.accentYellow.withOpacity(0.4),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ] : null,
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: hasSelection 
                    ? () => Navigator.pop(context, _filteredQualities[_selectedIndex!])
                    : null,
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Iconsax.arrow_down_2,
                        color: hasSelection ? Colors.black : AppTheme.textMuted,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        hasSelection 
                            ? 'تحميل ⚡ ${_filteredQualities[_selectedIndex!].formattedSize}'
                            : 'اختر جودة التحميل',
                        style: GoogleFonts.cairo(
                          color: hasSelection ? Colors.black : AppTheme.textMuted,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ToggleButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _ToggleButton({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          gradient: isSelected ? AppTheme.primaryGradient : null,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: isSelected ? Colors.white : AppTheme.textMuted, size: 18),
            const SizedBox(width: 8),
            Text(
              label,
              style: GoogleFonts.cairo(
                color: isSelected ? Colors.white : AppTheme.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
