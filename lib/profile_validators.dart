import 'l10n/app_strings.dart';

String? validateProfileName(String? value) {
  if (value == null || value.trim().isEmpty) {
    return tr('err_enter_name');
  }
  return null;
}

String? validateProfileEmail(String? value) {
  if (value == null || value.trim().isEmpty) {
    return tr('err_enter_email');
  }

  if (!value.contains('@') || !value.contains('.')) {
    return tr('err_enter_valid_email');
  }

  return null;
}
