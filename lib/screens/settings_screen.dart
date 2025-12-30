import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:iconsax/iconsax.dart';
import 'package:provider/provider.dart';
import '../providers/download_provider.dart';
import '../theme/app_theme.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('الإعدادات', style: GoogleFonts.cairo()),
        leading: IconButton(
          icon: const Icon(Iconsax.arrow_right_3, color: AppTheme.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Consumer<DownloadProvider>(
        builder: (_, p, __) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildSection('إعدادات التحميل', Iconsax.arrow_down_2, [
              _SettingTile(
                icon: Iconsax.hierarchy,
                title: 'التحميلات المتزامنة',
                subtitle: 'حتى ${p.maxConcurrent} تحميلات',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _CounterButton(icon: Iconsax.minus, onTap: p.maxConcurrent > 1 ? () => p.setMaxConcurrent(p.maxConcurrent - 1) : null),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text('${p.maxConcurrent}', style: GoogleFonts.cairo(color: AppTheme.primaryLight, fontWeight: FontWeight.bold, fontSize: 18)),
                    ),
                    _CounterButton(icon: Iconsax.add, onTap: p.maxConcurrent < 5 ? () => p.setMaxConcurrent(p.maxConcurrent + 1) : null),
                  ],
                ),
              ),
              _SettingTile(
                icon: Iconsax.notification,
                title: 'الإشعارات',
                subtitle: 'إشعار عند اكتمال التحميل',
                trailing: Switch(value: p.notifications, onChanged: p.setNotifications, activeColor: AppTheme.primaryColor),
              ),
              _SettingTile(
                icon: Iconsax.bubble,
                title: 'الفقاعة العائمة',
                subtitle: p.bubbleEnabled ? 'مفعّلة' : 'معطّلة',
                trailing: Switch(value: p.bubbleEnabled, onChanged: (_) => p.setBubbleEnabled(!p.bubbleEnabled), activeColor: AppTheme.primaryColor),
              ),
            ]),
            
            const SizedBox(height: 20),
            
            _buildSection('الإحصائيات', Iconsax.chart_21, [
              _SettingTile(icon: Iconsax.document, title: 'إجمالي التحميلات', subtitle: '${p.tasks.length} ملف'),
              _SettingTile(icon: Iconsax.tick_circle, title: 'المكتملة', subtitle: '${p.completedTasks.length} ملف'),
              _SettingTile(icon: Iconsax.pause_circle, title: 'المتوقفة', subtitle: '${p.pausedTasks.length} ملف'),
            ]),
            
            const SizedBox(height: 20),
            
            _buildSection('إدارة', Iconsax.setting_4, [
              _SettingTile(
                icon: Iconsax.broom,
                title: 'مسح المكتملة',
                subtitle: 'إزالة من القائمة فقط',
                onTap: p.completedTasks.isNotEmpty ? () => _showClearDialog(context, p) : null,
              ),
            ]),
            
            const SizedBox(height: 40),
            
            // معلومات التطبيق
            Center(
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: AppTheme.lightningGradient,
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: AppTheme.accentYellow.withOpacity(0.4), blurRadius: 20)],
                    ),
                    child: const Text('⚡', style: TextStyle(fontSize: 36)),
                  ),
                  const SizedBox(height: 16),
                  Text(AppTheme.appName, style: GoogleFonts.cairo(color: AppTheme.textPrimary, fontSize: 24, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text('الإصدار ${AppTheme.version}', style: GoogleFonts.cairo(color: AppTheme.textMuted)),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    decoration: BoxDecoration(
                      color: AppTheme.cardDark,
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(color: AppTheme.primaryColor.withOpacity(0.3)),
                    ),
                    child: Column(
                      children: [
                        Text('تم برمجته بواسطة', style: GoogleFonts.cairo(color: AppTheme.textMuted, fontSize: 12)),
                        const SizedBox(height: 4),
                        Text(AppTheme.developerName, style: GoogleFonts.cairo(color: AppTheme.primaryLight, fontSize: 14, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ],
              ).animate().fadeIn(delay: 300.ms).scale(begin: const Offset(0.9, 0.9)),
            ),
            
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(String title, IconData icon, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: AppTheme.primaryColor, size: 18),
            const SizedBox(width: 8),
            Text(title, style: GoogleFonts.cairo(color: AppTheme.primaryColor, fontSize: 14, fontWeight: FontWeight.w600)),
          ],
        ).animate().fadeIn().slideX(begin: -0.05),
        const SizedBox(height: 12),
        ...children,
      ],
    );
  }

  void _showClearDialog(BuildContext context, DownloadProvider p) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.surfaceDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('مسح المكتملة؟', style: GoogleFonts.cairo(color: AppTheme.textPrimary)),
        content: Text('سيتم إزالة التحميلات المكتملة من القائمة فقط، الملفات لن تُحذف.', style: GoogleFonts.cairo(color: AppTheme.textSecondary)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text('إلغاء', style: GoogleFonts.cairo())),
          ElevatedButton(onPressed: () { p.clearCompleted(); Navigator.pop(context); }, child: Text('مسح', style: GoogleFonts.cairo())),
        ],
      ),
    );
  }
}

class _SettingTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _SettingTile({required this.icon, required this.title, required this.subtitle, this.trailing, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.cardDark),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: AppTheme.primaryColor, size: 20),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: GoogleFonts.cairo(color: AppTheme.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
                      Text(subtitle, style: GoogleFonts.cairo(color: AppTheme.textMuted, fontSize: 12)),
                    ],
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
          ),
        ),
      ),
    ).animate().fadeIn().slideX(begin: 0.02);
  }
}

class _CounterButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  const _CounterButton({required this.icon, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.cardDark,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(icon, color: onTap != null ? AppTheme.textSecondary : AppTheme.textMuted, size: 18),
        ),
      ),
    );
  }
}
