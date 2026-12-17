import 'package:aura/features/video/videos_screen.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/discover/discover_screen.dart';
import '../features/home/home_screen.dart';
import '../features/library/library_screen.dart';
import '../features/library/library_search_screen.dart';
import '../features/library/domain/local_track.dart';
import '../features/player/now_playing_screen.dart';
import '../features/settings/settings_screen.dart';
import 'shell/aura_shell.dart';

final auraRouter = GoRouter(
  initialLocation: '/home',
  routes: [
    ShellRoute(
      builder: (context, state, child) => AuraShell(child: child),
      routes: [
        GoRoute(
          path: '/home',
          name: 'home',
          pageBuilder: (context, state) => _page(state, const HomeScreen()),
        ),
        GoRoute(
          path: '/discover',
          name: 'discover',
          pageBuilder: (context, state) => _page(state, const VideosScreen()),
        ),
        GoRoute(
          path: '/library',
          name: 'library',
          pageBuilder: (context, state) => _page(
            state,
            LibraryScreen(initialCategory: state.uri.queryParameters['view']),
          ),
        ),
        GoRoute(
          path: '/library/search',
          name: 'library-search',
          pageBuilder: (context, state) {
            final extra = state.extra;
            final tracks = extra is List<LocalTrack>
                ? extra
                : const <LocalTrack>[];
            return _page(state, LibrarySearchScreen(tracks: tracks));
          },
        ),
        GoRoute(
          path: '/profile',
          name: 'profile',
          pageBuilder: (context, state) => _page(state, const SettingsScreen()),
        ),
      ],
    ),
    GoRoute(
      path: '/now-playing',
      name: 'now-playing',
      pageBuilder: (context, state) => _page(state, const NowPlayingScreen()),
    ),
  ],
);

CustomTransitionPage<void> _page(
  GoRouterState state,
  Widget child,
) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 100),
    reverseTransitionDuration: const Duration(milliseconds: 150),
    transitionsBuilder: (
      context,
      animation,
      secondaryAnimation,
      child,
    ) {
      return FadeTransition(
        opacity: CurvedAnimation(
          parent: animation,
          curve: Curves.easeOut,
          reverseCurve: Curves.easeIn,
        ),
        child: child,
      );
    },
  );
}