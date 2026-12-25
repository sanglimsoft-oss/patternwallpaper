import 'package:flutter/widgets.dart';

extension L10n on BuildContext {
  /// The English or Korean text, following the current locale.
  String t(String en, String ko) =>
      Localizations.localeOf(this).languageCode == 'ko' ? ko : en;
}
