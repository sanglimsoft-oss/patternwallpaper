import 'package:flutter/material.dart';
import 'package:sanglimsoft_design/sanglimsoft_design.dart';

import '../../core/app_info.dart';
import '../../core/l10n.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final name = t(AppInfo.nameEn, AppInfo.nameKo);
    return Scaffold(
      appBar: AppBar(title: Text(t('Settings', '설정'))),
      body: ListView(
        children: [
          AboutTiles(
            appName: name,
            sourceUrl: AppInfo.sourceUrl,
            organizationUrl: AppInfo.organizationUrl,
            supportEmail: AppInfo.supportEmail,
          ),
        ],
      ),
    );
  }
}
