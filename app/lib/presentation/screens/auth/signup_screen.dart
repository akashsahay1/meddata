import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/app_info.dart';

import '../../../services/auth_service.dart';
import '../../../theme/app_theme.dart';
import '../../widgets/ui_kit.dart';
import 'auth_widgets.dart';

class SignupScreen extends StatefulWidget {
  /// Opens a link (tests pass a fake; the app opens it outside the app).
  final Future<void> Function(Uri uri)? open;

  const SignupScreen({super.key, this.open});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _referralCode = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  bool _agreed = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _referralCode.dispose();
    super.dispose();
  }

  Future<void> _signup() async {
    if (_busy) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    final List<String?> result = await Future.wait<String?>(<Future<String?>>[
      context.read<AuthService>().register(
        name: _name.text.trim(),
        email: _email.text.trim(),
        phone: _phone.text.trim(),
        password: _password.text,
        termsAccepted: _agreed,
        referralCode: _referralCode.text.trim(),
      ),
      Future<String?>.delayed(const Duration(milliseconds: 300), () => null),
    ]);
    final String? error = result.first;
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error)));
    } else {
      // Success: pop back; the root gate rebuilds into the app (trial active).
      Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
    }
  }

  Future<void> _openTerms() async {
    final Uri uri = Uri.parse('${AppInfo.website}/terms');
    if (widget.open != null) return widget.open!(uri);
    final bool ok = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    ).catchError((Object _) => false);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open ${uri.toString()}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const AuthHeader(
              title: 'Create your account',
              subtitle: 'Start your 7-day free trial',
            ),
            const SizedBox(height: 28),
            AuthCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  LabeledField(
                    label: 'Full name',
                    hint: 'Your name',
                    controller: _name,
                    validator: AuthValidators.required,
                  ),
                  const SizedBox(height: 16),
                  LabeledField(
                    label: 'Email',
                    hint: 'you@example.com',
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    validator: AuthValidators.email,
                  ),
                  const SizedBox(height: 16),
                  LabeledField(
                    label: 'Mobile number',
                    hint: '10-digit mobile number',
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    validator: AuthValidators.phone,
                  ),
                  const SizedBox(height: 16),
                  _PasswordField(
                    controller: _password,
                    obscure: _obscure,
                    onToggle: () => setState(() => _obscure = !_obscure),
                    onSubmitted: (_) => _signup(),
                  ),
                  const SizedBox(height: 16),
                  LabeledField(
                    label: 'Referral code (optional)',
                    hint: 'If someone gave you a code',
                    controller: _referralCode,
                  ),
                  const SizedBox(height: 12),
                  _TermsTick(
                    value: _agreed,
                    onChanged: (bool v) => setState(() => _agreed = v),
                    onOpenTerms: _openTerms,
                  ),
                  const SizedBox(height: 16),
                  if (_busy)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: null,
                        child: const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    )
                  else
                    PrimaryButton(label: 'Create account', onPressed: _signup),
                ],
              ),
            ),
            const SizedBox(height: 18),
            // Wraps "Log in" onto a second line with large text.
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(
                  'Already have an account? ',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.muted,
                  ),
                ),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Text(
                      'Log in',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Labeled password field with an obscure toggle, styled to match [LabeledField]
/// (12px muted label above a theme-styled field) while keeping the visibility
/// logic the signup form needs.
class _PasswordField extends StatelessWidget {
  final TextEditingController controller;
  final bool obscure;
  final VoidCallback onToggle;
  final ValueChanged<String> onSubmitted;

  const _PasswordField({
    required this.controller,
    required this.obscure,
    required this.onToggle,
    required this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.only(bottom: 7, left: 2),
          child: Text(
            'Password',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.muted,
            ),
          ),
        ),
        TextFormField(
          controller: controller,
          obscureText: obscure,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: onSubmitted,
          validator: AuthValidators.password,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.onSurface,
          ),
          decoration: InputDecoration(
            hintText: 'At least 8 characters',
            suffixIcon: IconButton(
              icon: Icon(
                obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: AppColors.muted,
              ),
              onPressed: onToggle,
              tooltip: obscure ? 'Show password' : 'Hide password',
            ),
          ),
        ),
      ],
    );
  }
}

/// "I agree to the Terms of use" tick. Sign-up is refused until it is ticked.
class _TermsTick extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final VoidCallback onOpenTerms;

  const _TermsTick({
    required this.value,
    required this.onChanged,
    required this.onOpenTerms,
  });

  @override
  Widget build(BuildContext context) {
    final TextStyle text = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: AppColors.ink,
    );
    return FormField<bool>(
      initialValue: value,
      validator: (bool? v) =>
          v == true ? null : 'Tick this to agree to the Terms of use',
      builder: (FormFieldState<bool> field) {
        final bool ticked = field.value ?? false;
        void set(bool v) {
          field.didChange(v);
          // Once a "please tick" error is showing, clear it as soon as it's ticked.
          if (field.hasError) field.validate();
          onChanged(v);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Checkbox(
                  value: ticked,
                  semanticLabel: 'I agree to the Terms of use',
                  onChanged: (bool? v) => set(v ?? false),
                ),
                Expanded(
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      GestureDetector(
                        onTap: () => set(!ticked),
                        child: Text('I agree to the ', style: text),
                      ),
                      TextButton(
                        onPressed: onOpenTerms,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                        ),
                        child: Text(
                          'Terms of use',
                          style: text.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                            decoration: TextDecoration.underline,
                            decorationColor: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (field.hasError)
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Text(
                  field.errorText!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
