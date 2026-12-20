import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'admin_home.dart';
import 'firebase_error.dart';
import 'forgot_password.dart';
import 'home.dart';
import 'l10n/app_strings.dart';
import 'ui_helpers.dart';
import 'app_settings.dart';
import 'register.dart';
import 'welcome.dart';

String _t(String en, String ar) => AppSettings.instance.isArabic ? ar : en;

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();

  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _isLoading = false;

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: emailController.text.trim(),
        password: passwordController.text,
      );

      final user = credential.user;

      if (user == null) {
        throw FirebaseAuthException(
          code: 'user-login-failed',
          message: 'Firebase could not log into this account.',
        );
      }

      if (!mounted) {
        return;
      }

      // Admin accounts go straight to the admin dashboard; everyone
      // else goes to the normal Home page. The role is stored in the
      // database under users/<uid>/role.
      var isAdmin = false;
      try {
        final roleSnapshot = await FirebaseDatabase.instance
            .ref('users/${user.uid}/role')
            .get();
        isAdmin = roleSnapshot.value?.toString() == 'admin';
      } catch (_) {
        isAdmin = false;
      }

      if (!mounted) {
        return;
      }

      // New accounts must confirm their email first, so fake or
      // mistyped emails can never be used. Admins and accounts created
      // before the rule started are not affected.
      await user.reload();
      final freshUser = FirebaseAuth.instance.currentUser ?? user;
      final createdAt = freshUser.metadata.creationTime;
      final mustVerify = !isAdmin &&
          !freshUser.emailVerified &&
          createdAt != null &&
          !createdAt.isBefore(verificationRequiredFrom);

      if (mustVerify) {
        if (!mounted) {
          return;
        }
        final resend = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(_t('Verify your email', 'يرجى تأكيد بريدك الإلكتروني')),
            content: Text(_t(
              'Your email is not verified yet. Open the link we sent to ${freshUser.email} and then log in again.',
              'لم يتم تأكيد بريدك الإلكتروني بعد. افتح الرابط الذي أرسلناه إلى ${freshUser.email} ثم سجّل الدخول مرة أخرى.',
            )),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(_t('Resend email', 'إعادة إرسال الرسالة')),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(_t('OK', 'حسناً')),
              ),
            ],
          ),
        );
        if (resend == true) {
          try {
            await freshUser.sendEmailVerification();
          } catch (_) {}
        }
        await FirebaseAuth.instance.signOut();
        return;
      }

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) =>
              isAdmin ? const AdminHomePage() : const HomePage(),
        ),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(firebaseErrorMessage(error)),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _goBack() {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
      return;
    }

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => const WelcomePage(),
      ),
    );
  }

  // Rebuild this page when the language changes, so every text switches
  // straight away (not only the toggle button itself).
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) => _buildPage(context),
    );
  }

  Widget _buildPage(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/bg.jpg',
            fit: BoxFit.cover,
          ),

          Container(
            color: Colors.black.withOpacity(0.62),
          ),

          SafeArea(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      const SizedBox(height: 80),

                      Text(
                        tr('welcome_back'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 50),

                      TextFormField(
                        controller: emailController,
                        keyboardType: TextInputType.emailAddress,
                        style: readableFieldStyle,
                        decoration: readableDecoration(tr('email_hint')),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return tr('err_enter_email');
                          }

                          if (!value.contains("@")) {
                            return tr('err_invalid_email');
                          }

                          return null;
                        },
                      ),

                      const SizedBox(height: 20),

                      TextFormField(
                        controller: passwordController,
                        obscureText: _obscurePassword,
                        style: readableFieldStyle,
                        decoration: readableDecoration(
                          tr('password_hint'),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                              color: Colors.brown,
                            ),
                            onPressed: () {
                              setState(() {
                                _obscurePassword = !_obscurePassword;
                              });
                            },
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return tr('err_enter_password');
                          }

                          if (value.length < 8) {
                            return tr('err_min_8_chars');
                          }

                          return null;
                        },
                      ),

                      const SizedBox(height: 30),

                      SizedBox(
                        width: double.infinity,
                        height: 55,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.brown[200],
                          ),
                          onPressed: _isLoading ? null : _login,
                          child: _isLoading
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  tr('login_button'),
                                  style: const TextStyle(
                                    color: Colors.black,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                      ),

                      const SizedBox(height: 20),

                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton(
                            onPressed: _isLoading
                                ? null
                                : () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => const RegisterPage(),
                                      ),
                                    );
                                  },
                            child: Text(
                              tr('register_link'),
                              style: const TextStyle(
                                color: Colors.amber,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _isLoading
                                ? null
                                : () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            const ForgotPasswordPage(),
                                      ),
                                    );
                                  },
                            child: Text(
                              tr('forgot_password_link'),
                              style: const TextStyle(
                                color: Colors.amber,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: IconButton(
                icon: const Icon(
                  Icons.arrow_back,
                  color: Colors.white,
                ),
                onPressed: _isLoading ? null : _goBack,
              ),
            ),
          ),

          // Language toggle (Arabic / English) in the top corner.
          const SafeArea(
            child: Align(
              alignment: AlignmentDirectional.topEnd,
              child: Padding(
                padding: EdgeInsets.all(10),
                child: LanguageToggleButton(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
