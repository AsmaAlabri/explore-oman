import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'firebase_error.dart';
import 'l10n/app_strings.dart';
import 'login.dart';
import 'user_roles.dart';
import 'ui_helpers.dart';
import 'app_settings.dart';

String _t(String en, String ar) => AppSettings.instance.isArabic ? ar : en;

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController nameController = TextEditingController();
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final TextEditingController confirmPasswordController =
      TextEditingController();

  final TextEditingController businessNameController = TextEditingController();
  final TextEditingController permitNumberController = TextEditingController();
  final TextEditingController authorityController = TextEditingController();
  DateTime? _permitExpiry;

  String _selectedRole = defaultUserRole;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;

  @override
  void dispose() {
    businessNameController.dispose();
    permitNumberController.dispose();
    authorityController.dispose();
    nameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();
    super.dispose();
  }

  bool isStrongPassword(String password) {
    final passwordRegExp = RegExp(
      r'^(?=.*[A-Z])(?=.*[a-z])(?=.*\d)(?=.*[^A-Za-z0-9]).{8,}$',
    );

    return passwordRegExp.hasMatch(password);
  }

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_selectedRole == 'business_owner') {
      final expiry = _permitExpiry;
      if (expiry == null || !expiry.isAfter(DateTime.now())) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_t(
              'Please choose a permit expiry date that is in the future.',
              'يرجى اختيار تاريخ انتهاء ترخيص في المستقبل.',
            )),
          ),
        );
        return;
      }
    }

    setState(() {
      _isLoading = true;
    });

    final name = nameController.text.trim();
    final email = emailController.text.trim();

    try {
      final credential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(
            email: email,
            password: passwordController.text,
          );

      final user = credential.user;

      if (user == null) {
        throw FirebaseAuthException(
          code: 'user-create-failed',
          message: 'Firebase could not create the account.',
        );
      }

      await user.updateDisplayName(name);

      // Send the verification link. The account cannot be used until
      // this email is confirmed, so fake emails are rejected.
      try {
        await user.sendEmailVerification();
      } catch (_) {}

      Object? profileSaveError;

      try {
        await FirebaseDatabase.instance.ref('users/${user.uid}').set({
          'name': name,
          'email': email,
          'role': _selectedRole,
          'createdAt': ServerValue.timestamp,
          if (_selectedRole == 'business_owner') ...{
            'approved': false,
            'businessPermit': {
              'businessName': businessNameController.text.trim(),
              'permitNumber': permitNumberController.text.trim(),
              'issuingAuthority': authorityController.text.trim(),
              'expiry': _permitExpiry!.toIso8601String().substring(0, 10),
            },
          },
        });
      } catch (error) {
        profileSaveError = error;
      }

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            profileSaveError == null
                ? (_selectedRole == 'business_owner'
                    ? _t(
                        'Account created. Verify your email using the link we sent, then wait for the admin to approve your business permit.',
                        'تم إنشاء الحساب. أكّد بريدك الإلكتروني عبر الرابط المرسل ثم انتظر موافقة المشرف على ترخيص نشاطك.',
                      )
                    : _t(
                        'Account created. Verify your email using the link we sent, then log in.',
                        'تم إنشاء الحساب. أكّد بريدك الإلكتروني عبر الرابط المرسل ثم سجّل الدخول.',
                      ))
                : tr('register_success_profile_fail'),
          ),
        ),
      );

      await FirebaseAuth.instance.signOut();

      if (!mounted) {
        return;
      }

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => const LoginPage(),
        ),
        (route) => false,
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
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    const SizedBox(height: 40),

                    Text(
                      tr('create_account'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 50),

                    TextFormField(
                      controller: nameController,
                      style: readableFieldStyle,
                      decoration: readableDecoration(tr('full_name_hint')),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return tr('err_enter_name');
                        }

                        if (value.trim().length < 3) {
                          return tr('err_name_min_3');
                        }

                        return null;
                      },
                    ),

                    const SizedBox(height: 20),

                    TextFormField(
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                      style: readableFieldStyle,
                      decoration: readableDecoration(tr('email_hint')),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return tr('err_enter_email');
                        }

                        final emailRegExp = RegExp(
                          r'^[\w\-.]+@([\w-]+\.)+[\w-]{2,4}$',
                        );

                        if (!emailRegExp.hasMatch(value.trim())) {
                          return tr('err_enter_valid_email');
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
                            _obscurePassword ? Icons.visibility_off : Icons.visibility,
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

                        if (!isStrongPassword(value)) {
                          return tr('err_password_strength');
                        }

                        return null;
                      },
                    ),

                    const SizedBox(height: 20),

                    TextFormField(
                      controller: confirmPasswordController,
                      obscureText: _obscureConfirmPassword,
                      style: readableFieldStyle,
                      decoration: readableDecoration(
                        tr('confirm_password_hint'),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureConfirmPassword ? Icons.visibility_off : Icons.visibility,
                            color: Colors.brown,
                          ),
                          onPressed: () {
                            setState(() {
                              _obscureConfirmPassword = !_obscureConfirmPassword;
                            });
                          },
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return tr('err_confirm_password');
                        }

                        if (value != passwordController.text) {
                          return tr('err_passwords_mismatch');
                        }

                        return null;
                      },
                    ),

                    const SizedBox(height: 20),

                    Text(
                      tr('role_selection_label'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    const SizedBox(height: 8),

                    Row(
                      children: registrableUserRoles.keys.map((roleKey) {
                        final selected = _selectedRole == roleKey;
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                            ),
                            child: _RoleOption(
                              label: roleLabelTr(roleKey),
                              icon: roleKey == 'tourist'
                                  ? Icons.travel_explore
                                  : Icons.storefront,
                              selected: selected,
                              onTap: _isLoading
                                  ? null
                                  : () {
                                      setState(() {
                                        _selectedRole = roleKey;
                                      });
                                    },
                            ),
                          ),
                        );
                      }).toList(),
                    ),

                    if (_selectedRole == 'business_owner') ...[
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.35),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.amber),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _t('Business permit details (checked by the admin)',
                                  'بيانات ترخيص النشاط (يراجعها المشرف)'),
                              style: const TextStyle(
                                color: Colors.amber,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: businessNameController,
                              style: readableFieldStyle,
                              decoration: readableDecoration(
                                  _t('Business name', 'اسم النشاط التجاري')),
                              validator: (v) =>
                                  _selectedRole == 'business_owner' &&
                                          (v == null || v.trim().length < 3)
                                      ? _t('Enter the business name',
                                          'أدخل اسم النشاط التجاري')
                                      : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: permitNumberController,
                              style: readableFieldStyle,
                              decoration: readableDecoration(_t(
                                  'Commercial registration / permit number',
                                  'رقم السجل التجاري / الترخيص')),
                              validator: (v) =>
                                  _selectedRole == 'business_owner' &&
                                          (v == null || v.trim().length < 4)
                                      ? _t('Enter a valid permit number',
                                          'أدخل رقم ترخيص صحيحاً')
                                      : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: authorityController,
                              style: readableFieldStyle,
                              decoration: readableDecoration(_t(
                                  'Issuing authority (e.g. Ministry of Commerce)',
                                  'جهة الإصدار (مثال: وزارة التجارة)')),
                              validator: (v) =>
                                  _selectedRole == 'business_owner' &&
                                          (v == null || v.trim().length < 3)
                                      ? _t('Enter the issuing authority',
                                          'أدخل جهة الإصدار')
                                      : null,
                            ),
                            const SizedBox(height: 12),
                            Material(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () async {
                                  final now = DateTime.now();
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate:
                                        _permitExpiry ?? now.add(const Duration(days: 365)),
                                    firstDate: now,
                                    lastDate: DateTime(now.year + 15),
                                  );
                                  if (picked != null) {
                                    setState(() => _permitExpiry = picked);
                                  }
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.event, color: Colors.brown),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          _permitExpiry == null
                                              ? _t('Permit expiry date', 'تاريخ انتهاء الترخيص')
                                              : _permitExpiry!
                                                  .toIso8601String()
                                                  .substring(0, 10),
                                          style: readableFieldStyle,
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
                    ],

                    const SizedBox(height: 15),

                    Text(
                      tr('password_requirements_hint'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    const SizedBox(height: 35),

                    SizedBox(
                      width: double.infinity,
                      height: 55,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.brown,
                        ),
                        onPressed: _isLoading ? null : _register,
                        child: _isLoading
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                tr('register_button'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                    ),

                    const SizedBox(height: 25),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          tr('already_have_account'),
                          style: const TextStyle(color: Colors.white),
                        ),
                        GestureDetector(
                          onTap: _isLoading
                              ? null
                              : () {
                                  Navigator.pushReplacement(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const LoginPage(),
                                    ),
                                  );
                                },
                          child: Text(
                            tr('login_button'),
                            style: const TextStyle(
                              color: Colors.amber,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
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

          const SafeArea(
            child: Align(
              alignment: AlignmentDirectional.topEnd,
              child: Padding(
                padding: EdgeInsets.all(10),
                child: LanguageToggleButton(),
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
                onPressed: _isLoading ? null : () => Navigator.pop(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One half of the Tourist / Local Business Owner toggle shown on
/// the registration page.
class _RoleOption extends StatelessWidget {
  const _RoleOption({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? Colors.brown[400] : Colors.white38,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 22),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight:
                      selected ? FontWeight.bold : FontWeight.normal,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}