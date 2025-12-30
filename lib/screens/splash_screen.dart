import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';
import 'home_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late AnimationController _lightningController;
  
  @override
  void initState() {
    super.initState();
    _lightningController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat(reverse: true);
    
    // الانتقال للشاشة الرئيسية بعد 3 ثواني
    Future.delayed(const Duration(milliseconds: 3500), () {
      if (mounted) {
        Navigator.pushReplacement(
          context,
          PageRouteBuilder(
            pageBuilder: (_, __, ___) => const HomeScreen(),
            transitionsBuilder: (_, animation, __, child) {
              return FadeTransition(opacity: animation, child: child);
            },
            transitionDuration: const Duration(milliseconds: 500),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _lightningController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundDark,
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.5,
            colors: [
              AppTheme.primaryColor.withOpacity(0.15),
              AppTheme.backgroundDark,
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Spacer(flex: 2),

              // أيقونة الصاعقة
              Center(child: _buildLightningIcon()),

              const SizedBox(height: 30),

              // اسم التطبيق
              Center(child: _buildAppName()),

              const SizedBox(height: 12),

              // الشعار
              Center(
                child: Text(
                  AppTheme.appSlogan,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.cairo(
                    fontSize: 18,
                    color: AppTheme.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ).animate()
                  .fadeIn(delay: 800.ms, duration: 600.ms)
                  .slideY(begin: 0.3, end: 0),
              ),

              const Spacer(flex: 2),

              // شريط التحميل
              Center(child: _buildLoadingIndicator()),

              const SizedBox(height: 40),

              // اسم المطور
              Center(child: _buildDeveloperInfo()),

              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLightningIcon() {
    return AnimatedBuilder(
      animation: _lightningController,
      builder: (context, child) {
        return Container(
          width: 140,
          height: 140,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [
                AppTheme.accentYellow.withOpacity(0.3 + _lightningController.value * 0.2),
                AppTheme.accentOrange.withOpacity(0.2),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: AppTheme.accentYellow.withOpacity(0.3 + _lightningController.value * 0.3),
                blurRadius: 40 + _lightningController.value * 20,
                spreadRadius: 10,
              ),
            ],
          ),
          child: Center(
            child: ShaderMask(
              shaderCallback: (bounds) => AppTheme.lightningGradient.createShader(bounds),
              child: const Text(
                '⚡',
                style: TextStyle(fontSize: 70, color: Colors.white),
              ),
            ),
          ),
        );
      },
    ).animate()
      .scale(duration: 800.ms, curve: Curves.elasticOut)
      .fadeIn(duration: 400.ms);
  }

  Widget _buildAppName() {
    return ShaderMask(
      shaderCallback: (bounds) => const LinearGradient(
        colors: [AppTheme.accentYellow, AppTheme.accentOrange, AppTheme.primaryLight],
      ).createShader(bounds),
      child: Text(
        AppTheme.appName,
        style: GoogleFonts.cairo(
          fontSize: 48,
          fontWeight: FontWeight.w900,
          color: Colors.white,
          letterSpacing: 2,
        ),
      ),
    ).animate()
      .fadeIn(delay: 400.ms, duration: 600.ms)
      .slideY(begin: 0.5, end: 0)
      .then()
      .shimmer(duration: 2.seconds, color: AppTheme.accentYellow.withOpacity(0.3));
  }

  Widget _buildLoadingIndicator() {
    return Column(
      children: [
        SizedBox(
          width: 200,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              backgroundColor: AppTheme.cardDark,
              valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.accentYellow),
              minHeight: 6,
            ),
          ),
        ).animate()
          .fadeIn(delay: 1200.ms)
          .slideX(begin: -0.3, end: 0),
        
        const SizedBox(height: 16),
        
        Text(
          'جاري التحميل...',
          style: GoogleFonts.cairo(
            fontSize: 14,
            color: AppTheme.textMuted,
          ),
        ).animate()
          .fadeIn(delay: 1400.ms),
      ],
    );
  }

  Widget _buildDeveloperInfo() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: BoxDecoration(
            color: AppTheme.surfaceDark.withOpacity(0.5),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: AppTheme.primaryColor.withOpacity(0.3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.code, color: AppTheme.primaryLight, size: 18),
              const SizedBox(width: 10),
              Text(
                'تم برمجته بواسطة',
                style: GoogleFonts.cairo(
                  fontSize: 12,
                  color: AppTheme.textMuted,
                ),
              ),
            ],
          ),
        ),
        
        const SizedBox(height: 8),
        
        Text(
          AppTheme.developerName,
          style: GoogleFonts.cairo(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: AppTheme.primaryLight,
          ),
        ),
        
        const SizedBox(height: 4),
        
        Text(
          'الإصدار ${AppTheme.version}',
          style: GoogleFonts.cairo(
            fontSize: 12,
            color: AppTheme.textMuted,
          ),
        ),
      ],
    ).animate()
      .fadeIn(delay: 1600.ms, duration: 800.ms)
      .slideY(begin: 0.3, end: 0);
  }
}
