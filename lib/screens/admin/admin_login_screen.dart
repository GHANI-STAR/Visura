import 'package:flutter/material.dart';
import 'package:visura/core/widgets/visura_animations.dart';
import 'package:visura/screens/admin/admin_home_screen.dart';
import 'package:visura/screens/kiosk/face_scan_screen.dart';
import '../../core/database/firebase_service.dart';

class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key});

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorMessage;
  int _shakeCount = 0;

  Future<void> _handleLogin() async {
    if (_isLoading) return;
    final password = _passwordController.text.trim();

    if (password.isEmpty) {
      setState(() {
        _errorMessage = 'Password tidak boleh kosong!';
        _shakeCount++;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final admin = await DatabaseService.verifyAdminPassword(password);
      if (!mounted) return;
      if (admin != null) {
        Navigator.pushReplacement(
          context,
          VisuraRoute(
            page: const AdminHomeScreen(),
            type: VisuraTransitionType.fadeScale,
          ),
        );
      } else {
        setState(() {
          _errorMessage = 'Password admin salah!';
          _shakeCount++;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _shakeCount++;
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF0F364E), Color(0xFF145E53)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              Positioned(
                top: 4,
                left: 4,
                child: VisuraPressScale(
                  child: IconButton(
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                    splashRadius: 24,
                    onPressed: () {
                      Navigator.pushReplacement(
                        context,
                        VisuraRoute(
                          page: const FaceScanScreen(),
                          type: VisuraTransitionType.fadeScale,
                        ),
                      );
                    },
                  ),
                ),
              ),
              Center(
                child: SingleChildScrollView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Hero(
                        tag: 'visura_logo',
                        child: Image.asset(
                          'assets/icon/logo_visura.png',
                          height: 56,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) {
                            return Image.asset(
                              'assets/logo2.png',
                              height: 56,
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stackTrace) {
                                return const Icon(
                                  Icons.menu_book_rounded,
                                  size: 48,
                                  color: Colors.white,
                                );
                              },
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 20),

                      VisuraEntrance(
                        delay: const Duration(milliseconds: 80),
                        child: Column(
                          children: [
                            const Text(
                              'Autentikasi Staf',
                              style: TextStyle(
                                fontSize: 23,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Masukkan akun petugas untuk mengakses panel admin',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Colors.white.withValues(alpha: 0.8),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 26),

                      // Area form yang otomatis bergetar saat error
                      VisuraShake(
                        shakeCount: _shakeCount,
                        child: Column(
                          children: [
                            AnimatedSize(
                              duration: const Duration(milliseconds: 240),
                              curve: Curves.easeOutCubic,
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 220),
                                child: _errorMessage != null
                                    ? Container(
                                        key: ValueKey(_errorMessage),
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 14, vertical: 10),
                                        margin:
                                            const EdgeInsets.only(bottom: 16),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFC02227)
                                              .withValues(alpha: 0.2),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                              color: const Color(0xFFC02227)),
                                        ),
                                        child: Text(
                                          _errorMessage!,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12),
                                        ),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            ),
                            VisuraEntrance(
                              delay: const Duration(milliseconds: 140),
                              child: _buildInputBox(
                                controller: _emailController,
                                hintText: 'Email Petugas',
                                prefixIcon: Icons.email_outlined,
                                isPassword: false,
                                textInputAction: TextInputAction.next,
                              ),
                            ),
                            const SizedBox(height: 14),
                            VisuraEntrance(
                              delay: const Duration(milliseconds: 200),
                              child: _buildInputBox(
                                controller: _passwordController,
                                hintText: 'Password',
                                prefixIcon: Icons.lock_outline_rounded,
                                isPassword: true,
                                obscureText: _obscurePassword,
                                textInputAction: TextInputAction.done,
                                onSubmitted: (_) => _handleLogin(),
                                onTogglePassword: () {
                                  setState(() {
                                    _obscurePassword = !_obscurePassword;
                                  });
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),

                      VisuraEntrance(
                        delay: const Duration(milliseconds: 260),
                        child: VisuraPressScale(
                          child: Container(
                            width: double.infinity,
                            height: 50,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(25),
                              color: Colors.white,
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black26,
                                  blurRadius: 10,
                                  offset: Offset(0, 4),
                                ),
                              ],
                            ),
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                shadowColor: Colors.transparent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(25),
                                ),
                              ),
                              onPressed: _isLoading ? null : _handleLogin,
                              child: const Text(
                                'Masuk ke Dasbor',
                                style: TextStyle(
                                  color: Color(0xFF0F364E),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInputBox({
    required TextEditingController controller,
    required String hintText,
    required IconData prefixIcon,
    required bool isPassword,
    bool obscureText = false,
    TextInputAction? textInputAction,
    ValueChanged<String>? onSubmitted,
    VoidCallback? onTogglePassword,
  }) {
    return Container(
      height: 52,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        obscureText: obscureText,
        textInputAction: textInputAction,
        onSubmitted: onSubmitted,
        textAlignVertical: TextAlignVertical.center,
        style: const TextStyle(fontSize: 14, color: Colors.black87),
        decoration: InputDecoration(
          isDense: true,
          hintText: hintText,
          hintStyle: const TextStyle(
            fontSize: 13,
            color: Colors.grey,
          ),
          prefixIcon: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Icon(
              prefixIcon,
              color: const Color(0xFF0F364E),
              size: 20,
            ),
          ),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 48,
            minHeight: 20,
          ),
          suffixIcon: isPassword
              ? IconButton(
                  icon: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder: (child, anim) =>
                        ScaleTransition(scale: anim, child: child),
                    child: Icon(
                      obscureText
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      key: ValueKey(obscureText),
                      color: Colors.grey,
                      size: 20,
                    ),
                  ),
                  splashRadius: 18,
                  onPressed: onTogglePassword,
                )
              : null,
          suffixIconConstraints: const BoxConstraints(
            minWidth: 46,
            minHeight: 20,
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.only(right: 14),
        ),
      ),
    );
  }
}