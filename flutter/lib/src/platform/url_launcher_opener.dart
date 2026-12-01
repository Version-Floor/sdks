// ignore_for_file: public_member_api_docs
import 'package:url_launcher/url_launcher.dart';

import '../interfaces.dart';

/// Opens URLs in the external application, without `canLaunchUrl`.
class UrlLauncherOpener implements VfUrlOpener {
  const UrlLauncherOpener();

  @override
  Future<bool> open(Uri url) async {
    try {
      return await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
