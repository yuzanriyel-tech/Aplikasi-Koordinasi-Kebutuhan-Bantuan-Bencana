import 'package:flutter/material.dart';

import '../data/auth_repository.dart';
import '../routes/app_routes.dart';
import '../theme/app_colors.dart';
import '../utils/validators.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/posko_dialog.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _submitted = false;
  String? _authError;

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _clearAuthError() {
    if (_authError != null) {
      setState(() => _authError = null);
    }
  }

  Future<void> _submit() async {
    setState(() {
      _submitted = true;
      _authError = null;
    });
    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    final success = AuthRepository.instance.login(
      _phoneController.text,
      _passwordController.text,
    );
    if (success) {
      Navigator.pushReplacementNamed(context, AppRoutes.home);
      return;
    }
    setState(() => _authError = 'Nomor telepon atau password salah');
  }

  void _lupaPassword() {
    showPoskoDialog(
      context,
      title: 'Lupa Password',
      message:
          'Hubungi koordinator posko untuk mengatur ulang password, atau gunakan akun demo: 081234567890 / password123.',
      confirmLabel: 'Mengerti',
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final safeHeight =
        (size.height - pad.top - pad.bottom).clamp(320.0, double.infinity);

    final loginCard = AuthFloatingCard(
      child: Form(
        key: _formKey,
        autovalidateMode: _submitted
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AuthPillField(
              controller: _phoneController,
              hintText: 'Nomor telepon',
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              validator: Validators.phone,
              onChanged: (_) => _clearAuthError(),
            ),
            const SizedBox(height: 12),
            AuthPillField(
              controller: _passwordController,
              hintText: 'Password',
              isPassword: true,
              textInputAction: TextInputAction.done,
              validator: (value) => Validators.requiredField(
                value,
                fieldName: 'Password',
              ),
              onChanged: (_) => _clearAuthError(),
            ),
            if (_authError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8, left: 16),
                child: Text(
                  _authError!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.danger,
                  ),
                ),
              ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: GestureDetector(
                onTap: _lupaPassword,
                child: const Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: 2,
                    horizontal: 4,
                  ),
                  child: Text(
                    'Lupa password?',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: Color(0xFF6B7280),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            AuthDarkButton(
              label: 'Masuk',
              onPressed: _submit,
            ),
            const SizedBox(height: 16),
            Center(
              child: GestureDetector(
                onTap: () => Navigator.pushNamed(
                  context,
                  AppRoutes.register,
                ),
                child: const Text.rich(
                  TextSpan(
                    text: 'Belum punya akun? ',
                    style: TextStyle(
                      fontSize: 14.5,
                      color: Color(0xFF6B7280),
                    ),
                    children: [
                      TextSpan(
                        text: 'Daftarkan Posko',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return Scaffold(
      backgroundColor: AppColors.splashBg,
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const AuthBackground(),
          Positioned.fill(
            child: _LoginKeyboardViewport(
              safeHeight: safeHeight,
              screenHeight: size.height,
              child: loginCard,
            ),
          ),
        ],
      ),
    );
  }
}

class _LoginKeyboardViewport extends StatelessWidget {
  const _LoginKeyboardViewport({
    required this.safeHeight,
    required this.screenHeight,
    required this.child,
  });

  final double safeHeight;
  final double screenHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final keyboardOpen = bottomInset > 0;
    final visibleHeight =
        (safeHeight - bottomInset).clamp(200.0, double.infinity);

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        bottom: !keyboardOpen,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(
            22,
            keyboardOpen ? 12 : 16,
            22,
            keyboardOpen ? 14 : 24,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (visibleHeight - (keyboardOpen ? 26 : 40))
                  .clamp(0.0, double.infinity),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                SizedBox(height: keyboardOpen ? 12 : screenHeight * 0.36),
                child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
