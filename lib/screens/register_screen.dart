import 'package:flutter/material.dart';

import '../data/auth_repository.dart';
import '../models/posko_location.dart';
import '../routes/app_routes.dart';
import '../services/notification_service.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../utils/validators.dart';
import '../widgets/auth_widgets.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _poskoController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  PoskoLocation _location = PoskoLocation.fallback;
  bool _locationSet = false;
  bool _submitted = false;
  String? _phoneError;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _poskoController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _pickLocation() async {
    final result = await Navigator.pushNamed<PoskoLocation>(
      context,
      AppRoutes.map,
      arguments: _location,
    );
    if (result != null && mounted) {
      setState(() {
        _location = result;
        _locationSet = true;
      });
    }
  }

  Future<void> _submit() async {
    setState(() {
      _submitted = true;
      _phoneError = null;
    });
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (AuthRepository.instance.isRegistered(_phoneController.text)) {
      setState(() => _phoneError = 'Nomor telepon sudah terdaftar');
      _formKey.currentState?.validate();
      return;
    }

    final registered = await AuthRepository.instance.registerWithServerCheck(
      name: _nameController.text,
      phone: _phoneController.text,
      password: _passwordController.text,
      poskoName: _poskoController.text,
      location: _location,
      online: AppState.instance.isOnline,
    );
    if (!mounted) return;
    if (!registered) {
      // Nomor sudah terdaftar di server (mis. dari HP lain): arahkan ke Masuk.
      setState(() => _phoneError =
          'Nomor sudah terdaftar. Silakan Masuk dengan akun ini.');
      _formKey.currentState?.validate();
      return;
    }
    await NotificationService.instance.showAccountNotification(
      title: 'Akun Posko Berhasil Dibuat',
      body:
          '${_poskoController.text.trim()} telah terdaftar. Silakan masuk ke aplikasi.',
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Akun berhasil dibuat. Silakan masuk.')),
    );
    Navigator.pushReplacementNamed(context, AppRoutes.login);
  }

  @override
  Widget build(BuildContext context) {
    final coords =
        '${_location.latitude.toStringAsFixed(4)}, ${_location.longitude.toStringAsFixed(4)}';
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final safeHeight =
        (size.height - pad.top - pad.bottom).clamp(320.0, double.infinity);

    return Scaffold(
      backgroundColor: AppColors.splashBg,
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const AuthBackground(),
          Positioned.fill(
            child: AuthKeyboardPadding(
              child: SafeArea(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton(
                          tooltip: 'Kembali',
                          onPressed: () => Navigator.maybePop(context),
                          icon: const Icon(
                            Icons.arrow_back,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      ),
                      SizedBox(
                        height: (safeHeight * 0.16).clamp(88.0, 155.0),
                      ),
                      AuthFloatingCard(
                        child: Form(
                          key: _formKey,
                          autovalidateMode: _submitted
                              ? AutovalidateMode.onUserInteraction
                              : AutovalidateMode.disabled,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              AuthPillField(
                                controller: _nameController,
                                hintText: 'Nama penanggung jawab',
                                textInputAction: TextInputAction.next,
                                validator: (value) => Validators.minLength(
                                  value,
                                  3,
                                  fieldName: 'Nama penanggung jawab',
                                ),
                              ),
                              const SizedBox(height: 12),
                              AuthPillField(
                                controller: _phoneController,
                                hintText: 'Nomor telepon',
                                keyboardType: TextInputType.phone,
                                textInputAction: TextInputAction.next,
                                validator: (value) =>
                                    Validators.phone(value) ?? _phoneError,
                                onChanged: (_) {
                                  if (_phoneError != null) {
                                    setState(() => _phoneError = null);
                                  }
                                },
                              ),
                              const SizedBox(height: 12),
                              AuthPillField(
                                controller: _poskoController,
                                hintText: 'Nama posko',
                                textInputAction: TextInputAction.next,
                                validator: (value) => Validators.minLength(
                                  value,
                                  3,
                                  fieldName: 'Nama posko',
                                ),
                              ),
                              const SizedBox(height: 12),
                              AuthPillField(
                                controller: _passwordController,
                                hintText: 'Password',
                                isPassword: true,
                                textInputAction: TextInputAction.next,
                                validator: Validators.password,
                              ),
                              const SizedBox(height: 12),
                              AuthPillField(
                                controller: _confirmController,
                                hintText: 'Ulangi password',
                                isPassword: true,
                                textInputAction: TextInputAction.done,
                                validator: (value) =>
                                    Validators.confirmPassword(
                                  value,
                                  _passwordController.text,
                                ),
                              ),
                              const SizedBox(height: 12),
                              InkWell(
                                onTap: _pickLocation,
                                borderRadius: BorderRadius.circular(28),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 16,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF3F4F6),
                                    borderRadius: BorderRadius.circular(28),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        _locationSet
                                            ? Icons.check_circle_outline_rounded
                                            : Icons.location_on_outlined,
                                        color: AppColors.primary,
                                        size: 21,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          _locationSet
                                              ? 'Lokasi dipilih · $coords'
                                              : 'Ambil lokasi GPS',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w500,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 18),
                              AuthDarkButton(
                                label: 'Daftar',
                                onPressed: _submit,
                              ),
                              const SizedBox(height: 16),
                              Center(
                                child: GestureDetector(
                                  onTap: () => Navigator.maybePop(context),
                                  child: const Text.rich(
                                    TextSpan(
                                      text: 'Sudah punya akun? ',
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        color: Color(0xFF6B7280),
                                      ),
                                      children: [
                                        TextSpan(
                                          text: 'Masuk',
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
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
