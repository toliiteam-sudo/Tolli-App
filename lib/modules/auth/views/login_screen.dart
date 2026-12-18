import 'package:flutter/material.dart';
import '../../../constants/app_assets.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/app_typography.dart';
import '../../../views/home_screen.dart';
import '../../../views/location_screen.dart';
import '../../../widgets/auth_step_progress.dart';
import '../../../widgets/custom_button.dart';
import '../controllers/auth_controller.dart';
import 'otp_screen.dart';
import 'welcome_screen.dart';

/// Legacy compatibility typedef while existing screens migrate imports.
typedef EmailScreen = LoginScreen;

/// Module 1 Login Screen supporting WhatsApp OTP (Phone), Email OTP, and Google Sign-In.
class LoginScreen extends StatefulWidget {
  final AuthController? authController;

  const LoginScreen({
    super.key,
    this.authController,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final AuthController _authController;
  late final TextEditingController _textController;

  @override
  void initState() {
    super.initState();
    _authController = widget.authController ?? AuthController.instance;
    // Default to WhatsApp OTP ('phone') per API contract; preserve if explicitly set to 'email'.
    if (_authController.state.authMode != 'email') {
      _authController.setAuthMode('phone');
    }
    _textController = TextEditingController(
      text: _authController.state.authMode == 'email'
          ? _authController.state.email
          : _authController.state.rawPhoneNumber,
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _handleSendOtp() async {
    FocusScope.of(context).unfocus();

    if (_authController.state.authMode == 'email') {
      if (!_authController.validateEmail(_textController.text)) return;
    } else {
      if (!_authController.validatePhone(_textController.text)) return;
    }

    final success = await _authController.sendOtp();
    if (!mounted) return;

    if (success) {
      Navigator.of(context).push(
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) => OtpScreen(
            authController: _authController,
          ),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            );
            return SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(1.0, 0.0),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            );
          },
          transitionDuration: const Duration(milliseconds: 300),
        ),
      );
    } else {
      final errorMsg = _authController.state.authMode == 'email'
          ? (_authController.state.emailError ?? 'Failed to send OTP')
          : (_authController.state.phoneError ?? 'Failed to send WhatsApp OTP');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMsg),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    }
  }

  Future<void> _handleGoogleSignIn() async {
    FocusScope.of(context).unfocus();
    final success = await _authController.signInWithGoogle();
    if (!mounted) return;

    if (success) {
      final targetScreen = _authController.state.isProfileComplete
          ? const HomeScreen()
          : LocationScreen(authController: _authController);

      Navigator.of(context).pushAndRemoveUntil(
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) => targetScreen,
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            );
            return SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(1.0, 0.0),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            );
          },
          transitionDuration: const Duration(milliseconds: 300),
        ),
        (route) => false,
      );
    } else if (_authController.state.authError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_authController.state.authError!),
          backgroundColor: const Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    }
  }

  void _handleBackNavigation() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) =>
              const WelcomeScreen(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
          transitionDuration: const Duration(milliseconds: 300),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBackNavigation();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF8FAFC),
          elevation: 0,
          leading: IconButton(
            icon: const Icon(
              Icons.arrow_back,
              color: Color(0xFF0F172A),
              size: 22,
            ),
            onPressed: _handleBackNavigation,
          ),
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return AnimatedBuilder(
                animation: _authController,
                builder: (context, child) {
                  final state = _authController.state;
                  final isEmailMode = state.authMode == 'email';

                  return SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: constraints.maxHeight),
                      child: IntrinsicHeight(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                              child: AuthStepProgress(
                                currentStep: 1,
                                totalSteps: 5,
                                title: "Let's get you started",
                                subtitle: isEmailMode
                                    ? 'Enter your email address to join activities and meet players nearby.'
                                    : 'Enter your mobile number to receive a 6-digit verification code on WhatsApp.',
                              ),
                            ),
                            const Spacer(),
                            Container(
                              width: double.infinity,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                borderRadius:
                                    BorderRadius.vertical(top: Radius.circular(32)),
                                boxShadow: [
                                  BoxShadow(
                                    color: Color(0x0C000000),
                                    blurRadius: 20,
                                    offset: Offset(0, -6),
                                  ),
                                ],
                              ),
                              padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 46,
                                        height: 46,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFEFF6FF),
                                          borderRadius: BorderRadius.circular(14),
                                        ),
                                        alignment: Alignment.center,
                                        child: Icon(
                                          isEmailMode
                                              ? Icons.mail_outline_rounded
                                              : Icons.chat_outlined,
                                          color: AppColors.primary,
                                          size: 24,
                                        ),
                                      ),
                                      const Spacer(),
                                      Container(
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF1F5F9),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        padding: const EdgeInsets.all(3),
                                        child: Row(
                                          children: [
                                            _AuthModePill(
                                              label: 'WhatsApp',
                                              selected: !isEmailMode,
                                              onTap: () {
                                                _authController.setAuthMode('phone');
                                                _textController.text = state.rawPhoneNumber;
                                              },
                                            ),
                                            _AuthModePill(
                                              label: 'Email',
                                              selected: isEmailMode,
                                              onTap: () {
                                                _authController.setAuthMode('email');
                                                _textController.text = state.email;
                                              },
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    "You're Almost There!",
                                    style: AppTypography.headline.copyWith(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      color: const Color(0xFF0F172A),
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  Text(
                                    isEmailMode
                                        ? 'Enter Email Address'
                                        : 'Enter WhatsApp Number',
                                    style: AppTypography.inputLabel.copyWith(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Container(
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: AppColors.inputFill,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: (isEmailMode
                                                ? state.emailError != null
                                                : state.phoneError != null)
                                            ? AppColors.borderError
                                            : AppColors.borderLight,
                                        width: (isEmailMode
                                                ? state.emailError != null
                                                : state.phoneError != null)
                                            ? 1.4
                                            : 1.0,
                                      ),
                                    ),
                                    padding: const EdgeInsets.symmetric(horizontal: 14),
                                    child: Row(
                                      children: [
                                        if (!isEmailMode) ...[
                                          Text(
                                            '+91  |',
                                            style: AppTypography.inputText.copyWith(
                                              color: AppColors.textPrimary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                        ] else ...[
                                          const Icon(
                                            Icons.alternate_email_rounded,
                                            size: 18,
                                            color: Color(0xFF94A3B8),
                                          ),
                                          const SizedBox(width: 10),
                                        ],
                                        Expanded(
                                          child: TextField(
                                            controller: _textController,
                                            keyboardType: isEmailMode
                                                ? TextInputType.emailAddress
                                                : TextInputType.phone,
                                            textInputAction: TextInputAction.done,
                                            maxLength: isEmailMode ? 50 : 15,
                                            style: AppTypography.inputText,
                                            decoration: InputDecoration(
                                              hintText: isEmailMode
                                                  ? 'name@example.com'
                                                  : 'Enter 10-digit number',
                                              hintStyle: const TextStyle(
                                                color: AppColors.textTertiary,
                                                fontSize: 15,
                                              ),
                                              border: InputBorder.none,
                                              isDense: true,
                                              counterText: '',
                                              contentPadding: EdgeInsets.zero,
                                            ),
                                            onChanged: (value) {
                                              if (isEmailMode) {
                                                state.email = value;
                                                _authController.clearEmailError();
                                              } else {
                                                state.rawPhoneNumber = value;
                                                state.phoneNumber = '+91 $value';
                                                _authController.clearPhoneError();
                                              }
                                            },
                                            onSubmitted: (_) => _handleSendOtp(),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isEmailMode && state.emailError != null) ...[
                                    const SizedBox(height: 6),
                                    Text(state.emailError!, style: AppTypography.errorText),
                                  ] else if (!isEmailMode && state.phoneError != null) ...[
                                    const SizedBox(height: 6),
                                    Text(state.phoneError!, style: AppTypography.errorText),
                                  ],
                                  const SizedBox(height: 18),
                                  CustomButton(
                                    text: 'Send OTP',
                                    height: 48,
                                    isLoading: state.isLoading,
                                    onPressed: _handleSendOtp,
                                  ),
                                  const SizedBox(height: 18),
                                  Center(
                                    child: Text(
                                      'By signing up, you agree to the\nTerms Of Service and Privacy Policy',
                                      textAlign: TextAlign.center,
                                      style: AppTypography.caption.copyWith(
                                        color: AppColors.textSecondary,
                                        fontSize: 12,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                  Row(
                                    children: [
                                      const Expanded(
                                        child: Divider(
                                          color: AppColors.borderLight,
                                          thickness: 1,
                                        ),
                                      ),
                                      Padding(
                                        padding:
                                            const EdgeInsets.symmetric(horizontal: 16),
                                        child: Text(
                                          'Or',
                                          style: AppTypography.caption.copyWith(
                                            color: AppColors.textSecondary,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                      const Expanded(
                                        child: Divider(
                                          color: AppColors.borderLight,
                                          thickness: 1,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 20),
                                  _GoogleAuthButton(
                                    height: 48,
                                    isLoading: state.isGoogleLoading,
                                    onTap: _handleGoogleSignIn,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class _AuthModePill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _AuthModePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 3,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? AppColors.primary : const Color(0xFF64748B),
          ),
        ),
      ),
    );
  }
}

class _GoogleAuthButton extends StatelessWidget {
  final double height;
  final bool isLoading;
  final VoidCallback onTap;

  const _GoogleAuthButton({
    this.height = 48,
    this.isLoading = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: isLoading ? null : onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: height,
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: const Color(0xFFE2E8F0),
            width: 1.2,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x05000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: isLoading
            ? const Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                  ),
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset(
                    AppAssets.googleLogoPng,
                    width: 20,
                    height: 20,
                    fit: BoxFit.contain,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Continue with Google',
                    style: AppTypography.titleMedium.copyWith(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
