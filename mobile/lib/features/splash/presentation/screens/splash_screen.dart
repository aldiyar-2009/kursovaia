import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studyplan/core/database/app_database.dart';
import 'package:studyplan/core/network/api_client.dart';
import 'package:studyplan/core/services/connect_link.dart';
import 'package:studyplan/core/settings/app_settings.dart';
import 'package:studyplan/core/theme/theme_ext.dart';
import 'package:studyplan/features/auth/data/session_service.dart';
import 'package:studyplan/features/auth/presentation/account_actions.dart';
import 'package:studyplan/features/auth/presentation/screens/edition_choice_screen.dart';
import 'package:studyplan/features/main_shell/presentation/screens/main_shell_screen.dart';

/// Logo, name and tagline while the saved session is restored; stays at
/// least [minVisible] so it does not flash.
class SplashScreen extends StatefulWidget {
  static const minVisible = Duration(milliseconds: 900);

  final AppDatabase db;
  final ApiClient apiClient;
  final AppSettings settings;

  const SplashScreen({
    super.key,
    required this.db,
    required this.apiClient,
    required this.settings,
  });

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    final shown = Future<void>.delayed(SplashScreen.minVisible);
    final prefs = await SharedPreferences.getInstance();
    await shown;
    final savedBaseUrl = prefs.getString(kApiBaseUrlPrefsKey)?.trim();
    if (savedBaseUrl != null && savedBaseUrl.isNotEmpty) {
      final staleLocalhost =
          kIsWeb &&
          savedBaseUrl.contains('127.0.0.1') &&
          !Uri.base.origin.contains('127.0.0.1');
      widget.apiClient.updateBaseUrl(
        staleLocalhost ? ApiClient.defaultBaseUrl : savedBaseUrl,
      );
    } else {
      widget.apiClient.updateBaseUrl(ApiClient.defaultBaseUrl);
    }

    final token = prefs.getString('jwt_token');
    final userData = prefs.getString('user_data');
    final groupData = prefs.getString('group_data');
    if (!mounted) return;

    if (token != null && userData != null) {
      widget.apiClient.updateToken(token);
      final user = jsonDecode(userData) as Map<String, dynamic>;
      final group = groupData != null
          ? jsonDecode(groupData) as Map<String, dynamic>
          : null;
      _navigateTo(
        MainShellScreen(
          db: widget.db,
          apiClient: widget.apiClient,
          settings: widget.settings,
          user: user,
          group: group,
        ),
      );
    } else if (prefs.getBool(kGuestModePrefsKey) == true &&
        widget.settings.edition != null) {
      // Chose «continue without signing in» earlier: every tab is available
      // in guest mode, with a banner offering sign-in and demo mode.
      _navigateTo(
        MainShellScreen(
          db: widget.db,
          apiClient: widget.apiClient,
          settings: widget.settings,
          user: guestUser(),
        ),
      );
    } else {
      // University or college first, then sign-in or demo mode.
      _navigateTo(
        EditionChoiceScreen(
          deps: AppDeps(
            db: widget.db,
            apiClient: widget.apiClient,
            settings: widget.settings,
          ),
        ),
      );
    }
  }

  void _navigateTo(Widget target) {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (_, animation, _) =>
            FadeTransition(opacity: animation, child: target),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      backgroundColor: palette.background,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppLogo(),
              const SizedBox(height: 16),
              Text(
                context.l10n.common_appName,
                style: context.text.headlineMedium,
              ),
              const SizedBox(height: 4),
              Text(
                context.l10n.auth_tagline,
                textAlign: TextAlign.center,
                style: context.text.bodyMedium!.copyWith(
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// StudyPlan mark: a calendar with a check on the primary colour.
class AppLogo extends StatelessWidget {
  final double size;

  const AppLogo({super.key, this.size = 72});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      label: context.l10n.common_appName,
      image: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: palette.primary,
          borderRadius: BorderRadius.circular(size * 0.22),
        ),
        child: Icon(
          Icons.event_available_outlined,
          size: size * 0.5,
          color: palette.onPrimary,
        ),
      ),
    );
  }
}
