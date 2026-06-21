import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/services/firebase_auth_service.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../dashboard/presentation/home_shell.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final formKey = GlobalKey<FormState>();
  final email = TextEditingController(text: 'demo@invoiceiq.ai');
  final password = TextEditingController(text: '123456');
  bool register = false;
  bool obscure = true;
  bool loading = false;

  Future<void> submit() async {
    if (!formKey.currentState!.validate()) return;
    setState(() => loading = true);
    try {
      if (register) {
        await FirebaseAuthService().register(email.text, password.text);
      } else {
        await FirebaseAuthService().signIn(email.text, password.text);
      }
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const HomeShell()),
      );
    } on AppException catch (error) {
      if (mounted) showMessage(context, error.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      children: [
                        AppLogo(),
                        SizedBox(width: 12),
                        Expanded(child: AppBrandTitle(fontSize: 24)),
                      ],
                    ),
                    const SizedBox(height: 32),
                    Text(
                      register ? 'Create Account' : 'Welcome Back',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      register
                          ? 'Start organizing your invoices'
                          : 'Sign in to continue',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                    const SizedBox(height: 28),
                    const Text(
                      'Email Address',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 7),
                    TextFormField(
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Email is required';
                        }
                        if (!value.contains('@')) return 'Enter a valid email';
                        return null;
                      },
                      decoration: const InputDecoration(
                        hintText: 'example@email.com',
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Password',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 7),
                    TextFormField(
                      controller: password,
                      obscureText: obscure,
                      validator: (value) => (value?.length ?? 0) < 6
                          ? 'Use at least 6 characters'
                          : null,
                      decoration: InputDecoration(
                        hintText: '••••••••',
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => obscure = !obscure),
                          icon: Icon(
                            obscure
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                        ),
                      ),
                    ),
                    if (!register)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () async {
                            if (!email.text.contains('@')) {
                              showMessage(
                                context,
                                'Enter your email address first.',
                              );
                              return;
                            }
                            try {
                              await FirebaseAuthService().resetPassword(
                                email.text,
                              );
                              if (context.mounted) {
                                showMessage(
                                  context,
                                  'Password reset email sent.',
                                );
                              }
                            } on AppException catch (error) {
                              if (context.mounted) {
                                showMessage(context, error.message);
                              }
                            }
                          },
                          child: const Text('Forgot Password?'),
                        ),
                      )
                    else
                      const SizedBox(height: 20),
                    FilledButton(
                      onPressed: loading ? null : submit,
                      child: loading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(register ? 'Create Account' : 'Login'),
                    ),
                    const SizedBox(height: 15),
                    TextButton(
                      onPressed: () => setState(() => register = !register),
                      child: Text(
                        register
                            ? 'Already have an account? Login'
                            : "Don't have an account? Sign Up",
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
