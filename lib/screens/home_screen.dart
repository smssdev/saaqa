import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:iconsax/iconsax.dart';
import 'package:provider/provider.dart';
import '../models/download_task.dart';
import '../providers/download_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/download_card.dart';
import '../widgets/quality_selector.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  final _urlController = TextEditingController();
  late TabController _tabController;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _urlController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _handleUrl(String url) async {
    if (url.trim().isEmpty) return;

    setState(() => _isLoading = true);

    try {
      final provider = context.read<DownloadProvider>();
      final videoInfo = await provider.getVideoInfo(url.trim());

      if (!mounted) return;

      final quality = await QualitySelector.show(context, videoInfo);

      if (quality != null && mounted) {
        String ext = quality.isAudioOnly
            ? (quality.format == 'mp3' ? '.mp3' : '.m4a')
            : '.${quality.format}';

        String fileName = videoInfo.title;
        if (!fileName.endsWith(ext)) fileName += ext;

        await provider.addDownload(
          url: url,
          fileName: fileName,
          thumbnailUrl: videoInfo.thumbnailUrl,
          quality: quality.quality,
          resolution: quality.resolution,
          downloadUrl: quality.url,
          totalSize: quality.size,
          isAudio: quality.isAudioOnly,
          videoId: videoInfo.id,
          qualityHeight: quality.height,
        );

        _urlController.clear();
        _showSnackbar('بدأ التحميل ⚡', AppTheme.successColor);
      }
    } catch (e) {
      _showSnackbar('خطأ: ${e.toString()}', AppTheme.errorColor);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSnackbar(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: GoogleFonts.cairo(fontWeight: FontWeight.w600)),
        backgroundColor: AppTheme.cardDark,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && data!.text!.contains('http')) {
      _urlController.text = data.text!;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildUrlInput(),
            _buildTabs(),
            Expanded(child: _buildTabViews()),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Row(
        children: [
          // الشعار
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              gradient: AppTheme.lightningGradient,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.accentYellow.withOpacity(0.4),
                  blurRadius: 15,
                ),
              ],
            ),
            child: const Text('⚡', style: TextStyle(fontSize: 22)),
          ).animate().scale(delay: 200.ms),
          
          const SizedBox(width: 14),
          
          // العنوان
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppTheme.appName,
                  style: GoogleFonts.cairo(
                    color: AppTheme.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ).animate().fadeIn().slideX(begin: -0.1),
                Consumer<DownloadProvider>(
                  builder: (_, p, __) => Text(
                    p.activeCount > 0 
                        ? '${p.activeCount} تحميل نشط • ${p.formattedTotalSpeed}'
                        : 'جاهز للتحميل ⚡',
                    style: GoogleFonts.cairo(
                      color: p.activeCount > 0 ? AppTheme.accentYellow : AppTheme.textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          
          // زر الفقاعة
          Consumer<DownloadProvider>(
            builder: (_, p, __) => _BubbleButton(
              isEnabled: p.bubbleEnabled,
              onTap: () => _toggleBubble(p),
            ),
          ),
          
          const SizedBox(width: 8),
          
          // الإعدادات
          IconButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
            icon: const Icon(Iconsax.setting_2, color: AppTheme.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildUrlInput() {
    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceDark,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.cardDark),
      ),
      child: Column(
        children: [
          TextField(
            controller: _urlController,
            style: GoogleFonts.cairo(color: AppTheme.textPrimary),
            decoration: InputDecoration(
              hintText: 'الصق رابط يوتيوب أو أي فيديو...',
              hintStyle: GoogleFonts.cairo(color: AppTheme.textMuted),
              prefixIcon: const Icon(Iconsax.link_21, color: AppTheme.textMuted),
              suffixIcon: IconButton(
                icon: const Icon(Iconsax.clipboard_text, color: AppTheme.primaryColor),
                onPressed: _pasteFromClipboard,
              ),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.all(16),
            ),
            onSubmitted: _handleUrl,
          ),
          
          Container(height: 1, color: AppTheme.cardDark),
          
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                _QuickChip(label: 'يوتيوب', icon: Iconsax.video_play, color: Colors.red,
                  onTap: () { _urlController.text = 'https://youtube.com/watch?v='; }),
                
                const Spacer(),
                
                _isLoading
                    ? const SizedBox(
                        width: 24, height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accentYellow),
                      )
                    : Container(
                        decoration: BoxDecoration(
                          gradient: AppTheme.lightningGradient,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(color: AppTheme.accentYellow.withOpacity(0.4), blurRadius: 12),
                          ],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => _handleUrl(_urlController.text),
                            borderRadius: BorderRadius.circular(12),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                              child: Row(
                                children: [
                                  const Icon(Iconsax.arrow_down_2, color: Colors.black, size: 18),
                                  const SizedBox(width: 6),
                                  Text('تحميل', style: GoogleFonts.cairo(
                                    color: Colors.black, fontWeight: FontWeight.bold,
                                  )),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
              ],
            ),
          ),
        ],
      ),
    ).animate().fadeIn(delay: 300.ms).slideY(begin: 0.1);
  }

  Widget _buildTabs() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceDark,
        borderRadius: BorderRadius.circular(14),
      ),
      child: TabBar(
        controller: _tabController,
        indicator: BoxDecoration(
          gradient: AppTheme.primaryGradient,
          borderRadius: BorderRadius.circular(10),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        indicatorPadding: const EdgeInsets.all(4),
        labelColor: Colors.white,
        unselectedLabelColor: AppTheme.textMuted,
        labelStyle: GoogleFonts.cairo(fontSize: 12, fontWeight: FontWeight.w600),
        tabs: [
          _buildTab('نشط', Iconsax.arrow_down_2, (p) => p.activeTasks.length),
          _buildTab('متوقف', Iconsax.pause, (p) => p.pausedTasks.length),
          _buildTab('مكتمل', Iconsax.tick_circle, (p) => p.completedTasks.length),
          _buildTab('الكل', Iconsax.document, (p) => p.tasks.length),
        ],
      ),
    ).animate().fadeIn(delay: 400.ms);
  }

  Widget _buildTab(String label, IconData icon, int Function(DownloadProvider) count) {
    return Tab(
      child: Consumer<DownloadProvider>(
        builder: (_, p, __) {
          final c = count(p);
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16),
              const SizedBox(width: 4),
              Text('$label${c > 0 ? " ($c)" : ""}'),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTabViews() {
    return TabBarView(
      controller: _tabController,
      children: [
        _buildList((t) => t.isActive || t.status == DownloadStatus.queued),
        _buildList((t) => t.status == DownloadStatus.paused),
        _buildList((t) => t.status == DownloadStatus.completed),
        _buildList((_) => true),
      ],
    );
  }

  Widget _buildList(bool Function(DownloadTask) filter) {
    return Consumer<DownloadProvider>(
      builder: (_, p, __) {
        final tasks = p.tasks.where(filter).toList();
        
        if (tasks.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Iconsax.document_download, size: 70, color: AppTheme.textMuted.withOpacity(0.3)),
                const SizedBox(height: 16),
                Text('لا توجد تحميلات', style: GoogleFonts.cairo(color: AppTheme.textMuted)),
              ],
            ).animate().fadeIn(),
          );
        }
        
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: tasks.length,
          itemBuilder: (_, i) {
            final t = tasks[i];
            return DownloadCard(
              task: t,
              onPause: () => p.pauseDownload(t.id),
              onResume: () => p.resumeDownload(t.id),
              onCancel: () => p.cancelDownload(t.id),
              onRetry: () => p.retryDownload(t.id),
              onDelete: () => _showDeleteDialog(t),
            );
          },
        );
      },
    );
  }

  void _showDeleteDialog(DownloadTask task) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.surfaceDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Iconsax.trash, color: AppTheme.errorColor),
            const SizedBox(width: 10),
            Text('حذف', style: GoogleFonts.cairo(color: AppTheme.textPrimary)),
          ],
        ),
        content: Text(
          'هل تريد حذف "${task.fileName}"؟',
          style: GoogleFonts.cairo(color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('إلغاء', style: GoogleFonts.cairo()),
          ),
          ElevatedButton(
            onPressed: () {
              context.read<DownloadProvider>().deleteTask(task.id, deleteFile: true);
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.errorColor),
            child: Text('حذف', style: GoogleFonts.cairo()),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleBubble(DownloadProvider p) async {
    if (!p.bubbleEnabled) {
      // عرض رسالة توضيحية قبل طلب الإذن
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: AppTheme.surfaceDark,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              const Text('🫧', style: TextStyle(fontSize: 28)),
              const SizedBox(width: 10),
              Expanded(
                child: Text('الفقاعة العائمة', style: GoogleFonts.cairo(color: AppTheme.textPrimary)),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'تتيح لك الفقاعة العائمة:',
                style: GoogleFonts.cairo(color: AppTheme.textPrimary, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                '• متابعة تقدم التحميل من أي تطبيق\n'
                '• التحكم في التحميل بضغطة واحدة\n'
                '• ستظهر فوق جميع التطبيقات',
                style: GoogleFonts.cairo(color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 12),
              Text(
                'سيُطلب منك السماح بـ "العرض فوق التطبيقات"',
                style: GoogleFonts.cairo(color: AppTheme.accentYellow, fontSize: 12),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text('إلغاء', style: GoogleFonts.cairo()),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: Text('تفعيل', style: GoogleFonts.cairo()),
            ),
          ],
        ),
      );

      if (ok != true) return;
    }

    await p.setBubbleEnabled(!p.bubbleEnabled);

    // إظهار رسالة تأكيد
    if (mounted) {
      _showSnackbar(
        p.bubbleEnabled ? 'تم تفعيل الفقاعة العائمة 🫧' : 'تم إيقاف الفقاعة العائمة',
        p.bubbleEnabled ? AppTheme.successColor : AppTheme.textMuted,
      );
    }
  }
}

class _BubbleButton extends StatelessWidget {
  final bool isEnabled;
  final VoidCallback onTap;
  const _BubbleButton({required this.isEnabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          gradient: isEnabled ? AppTheme.primaryGradient : null,
          color: isEnabled ? null : AppTheme.cardDark,
          borderRadius: BorderRadius.circular(20),
          boxShadow: isEnabled ? [
            BoxShadow(color: AppTheme.primaryColor.withOpacity(0.4), blurRadius: 10),
          ] : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🫧', style: TextStyle(fontSize: 14)),
            const SizedBox(width: 4),
            Text(
              isEnabled ? 'ON' : 'OFF',
              style: GoogleFonts.cairo(
                color: isEnabled ? Colors.white : AppTheme.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _QuickChip({required this.label, required this.icon, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withOpacity(0.15),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(icon, color: color, size: 14),
              const SizedBox(width: 6),
              Text(label, style: GoogleFonts.cairo(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}
