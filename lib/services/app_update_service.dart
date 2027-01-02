import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/constants/colors.dart';
import '../routes/app_routes.dart';

/// Checks GitHub Releases for a newer APK and shows an "Update available"
/// pop-up once per app launch.
///
/// To publish an update: raise `version:` in pubspec.yaml, build the APK and
/// create a GitHub Release whose tag is the new version (for example
/// `v1.0.2+3`) with the APK attached. Every installed copy with a lower
/// version will offer the update the next time it is opened.
class AppUpdateService {
  AppUpdateService._();

  static final AppUpdateService instance = AppUpdateService._();

  static const String checkUrl = String.fromEnvironment(
    'UPDATE_CHECK_URL',
    defaultValue:
        'https://api.github.com/repos/intellektproject-maker/intellekt_mobile/releases/latest',
  );

  bool _started = false;

  /// Starts the check in the background. Never throws: any network or
  /// parsing problem simply means no pop-up.
  void start(GoRouter router) {
    if (_started) return;
    _started = true;
    unawaited(_run(router));
  }

  Future<void> _run(GoRouter router) async {
    try {
      final release = await _fetchLatest();
      if (release == null) return;

      final info = await PackageInfo.fromPlatform();
      final current = AppVersion.parse('${info.version}+${info.buildNumber}');
      if (current == null || release.version.compareTo(current) <= 0) return;

      final context = await _waitForScreen(router);
      if (context == null || !context.mounted) return;
      await _showDialog(context, release, info.version);
    } catch (e) {
      debugPrint('[AppUpdate] check skipped: $e');
    }
  }

  Future<ReleaseInfo?> _fetchLatest() async {
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 8),
      headers: {'Accept': 'application/vnd.github+json'},
      validateStatus: (status) => status != null && status < 500,
    ));
    final response = await dio.get<dynamic>(checkUrl);
    if (response.statusCode != 200 || response.data is! Map) return null;
    return ReleaseInfo.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  /// Waits until the splash screen has gone, so the pop-up is not removed by
  /// the first navigation.
  Future<BuildContext?> _waitForScreen(GoRouter router) async {
    for (var i = 0; i < 60; i++) {
      final context = router.routerDelegate.navigatorKey.currentContext;
      final location =
          router.routerDelegate.currentConfiguration.uri.path;
      if (context != null && location.isNotEmpty && location != AppRoutes.splash) {
        await Future.delayed(const Duration(milliseconds: 800));
        return router.routerDelegate.navigatorKey.currentContext;
      }
      await Future.delayed(const Duration(milliseconds: 500));
    }
    return null;
  }

  Future<void> _showDialog(
    BuildContext context,
    ReleaseInfo release,
    String currentVersion,
  ) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
        title: Row(
          children: [
            const Icon(Icons.system_update, color: AppColors.primary, size: 28),
            const SizedBox(width: 12),
            const Expanded(child: Text('Update available')),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'A new version (${release.version.name}) is ready. '
                'You have $currentVersion.',
              ),
              if (release.notes.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  "What's new",
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(release.notes.trim()),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Later'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              final uri = Uri.tryParse(release.downloadUrl);
              if (uri == null) return;
              try {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              } catch (e) {
                debugPrint('[AppUpdate] could not open $uri: $e');
                if (!context.mounted) return;
                ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Could not open the download\n'
                      'Reason: The phone has no browser that can open it.\n'
                      'Solution: Ask the admin for the newest app file.',
                    ),
                  ),
                );
              }
            },
            child: const Text('Update now'),
          ),
        ],
      ),
    );
  }
}

class ReleaseInfo {
  final AppVersion version;
  final String notes;
  final String downloadUrl;

  ReleaseInfo({
    required this.version,
    required this.notes,
    required this.downloadUrl,
  });

  static ReleaseInfo? fromJson(Map<String, dynamic> json) {
    if (json['draft'] == true || json['prerelease'] == true) return null;
    final version = AppVersion.parse('${json['tag_name'] ?? ''}');
    if (version == null) return null;

    String? apkUrl;
    final assets = json['assets'];
    if (assets is List) {
      for (final asset in assets) {
        if (asset is Map &&
            '${asset['name']}'.toLowerCase().endsWith('.apk') &&
            asset['browser_download_url'] is String) {
          apkUrl = asset['browser_download_url'] as String;
          break;
        }
      }
    }
    final url = apkUrl ?? json['html_url'];
    if (url is! String || url.isEmpty) return null;

    return ReleaseInfo(
      version: version,
      notes: '${json['body'] ?? ''}',
      downloadUrl: url,
    );
  }
}

/// A version such as `1.0.2+3` or `v1.0.2`. The build number after `+` is
/// compared only when the release tag has one.
class AppVersion implements Comparable<AppVersion> {
  final List<int> parts;
  final int? build;

  AppVersion(this.parts, this.build);

  String get name => parts.join('.');

  static AppVersion? parse(String raw) {
    final match =
        RegExp(r'^[vV]?(\d+)(?:\.(\d+))?(?:\.(\d+))?(?:\+(\d+))?$')
            .firstMatch(raw.trim());
    if (match == null) return null;
    return AppVersion(
      [
        int.parse(match.group(1)!),
        int.parse(match.group(2) ?? '0'),
        int.parse(match.group(3) ?? '0'),
      ],
      match.group(4) == null ? null : int.parse(match.group(4)!),
    );
  }

  @override
  int compareTo(AppVersion other) {
    for (var i = 0; i < 3; i++) {
      final diff = parts[i].compareTo(other.parts[i]);
      if (diff != 0) return diff;
    }
    if (build == null || other.build == null) return 0;
    return build!.compareTo(other.build!);
  }
}
