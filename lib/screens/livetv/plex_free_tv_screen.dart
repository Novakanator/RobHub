import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../focus/focusable_wrapper.dart';
import '../../mixins/refreshable.dart';
import '../../navigation/main_screen_scope.dart';
import '../../profiles/active_profile_provider.dart';
import '../../profiles/profile.dart';
import '../../services/plex_free_tv.dart';

/// A local launcher, not a web view. Selecting the tab never starts a stream,
/// loads remote images, or opens another application.
class PlexFreeTvScreen extends StatefulWidget {
  const PlexFreeTvScreen({super.key, this.open = openPlexFreeTv});

  final Future<bool> Function(PlexFreeTv) open;

  @override
  State<PlexFreeTvScreen> createState() => _PlexFreeTvScreenState();
}

class _PlexFreeTvScreenState extends State<PlexFreeTvScreen> implements FocusableTab {
  static const _stations = [PlexFreeTv.nfl, PlexFreeTv.nbc, PlexFreeTv.moviesphere, PlexFreeTv.deal];
  static const _categories = [PlexFreeTv.sports, PlexFreeTv.news, PlexFreeTv.movies, PlexFreeTv.family];
  final _nodes = {for (final target in PlexFreeTv.values) target: FocusNode(debugLabel: target.label)};
  bool _opening = false;

  @override
  void dispose() {
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  void focusActiveTabIfReady() => _nodes[PlexFreeTv.guide]!.requestFocus();

  Future<void> _open(PlexFreeTv target) async {
    if (_opening) return;
    _opening = true;
    try {
      final opened = await widget.open(target);
      if (!mounted || opened || !TickerMode.getValuesNotifier(context).value.enabled) return;
      await showDialog<void>(
        context: context,
        builder: (context) => _LinkHelp(target: target),
      );
    } finally {
      _opening = false;
    }
  }

  IconData _icon(PlexFreeTv target) => switch (target) {
    PlexFreeTv.guide => Icons.live_tv_rounded,
    PlexFreeTv.nfl => Icons.sports_football_rounded,
    PlexFreeTv.nbc => Icons.public_rounded,
    PlexFreeTv.moviesphere => Icons.theaters_rounded,
    PlexFreeTv.deal => Icons.business_center_rounded,
    PlexFreeTv.sports => Icons.sports_soccer_rounded,
    PlexFreeTv.news => Icons.newspaper_rounded,
    PlexFreeTv.movies => Icons.movie_rounded,
    PlexFreeTv.family => Icons.family_restroom_rounded,
  };

  Widget _tile(PlexFreeTv target, {required bool first, required bool last, PlexFreeTv? up, PlexFreeTv? down}) {
    final colors = Theme.of(context).colorScheme;
    final guide = target == PlexFreeTv.guide;
    void activate() => unawaited(_open(target));
    return FocusableWrapper(
      focusNode: _nodes[target],
      onNavigateLeft: first ? () => MainScreenFocusScope.focusSidebarOf(context) : null,
      onNavigateRight: last ? () {} : null,
      onNavigateUp: () { if (up != null) _nodes[up]!.requestFocus(); },
      onNavigateDown: () { if (down != null) _nodes[down]!.requestFocus(); },
      onSelect: activate,
      semanticLabel: target.label,
      borderRadius: 12,
      disableScale: true,
      child: GestureDetector(
        onTap: activate,
        behavior: HitTestBehavior.opaque,
        child: Container(
          constraints: BoxConstraints(minHeight: guide ? 76 : 88),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: guide ? Color.alphaBlend(colors.primary.withValues(alpha: 0.12), colors.surface) : colors.surface,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          alignment: Alignment.center,
          child: guide
              ? Row(
                  children: [
                    Icon(_icon(target), color: colors.primary, size: 28),
                    const SizedBox(width: 14),
                    Expanded(child: Text(target.label, style: Theme.of(context).textTheme.titleMedium)),
                    Icon(Icons.open_in_new_rounded, color: colors.primary, size: 22),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_icon(target), color: colors.primary),
                    const SizedBox(height: 10),
                    Text(target.label, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleSmall),
                  ],
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final profile = context.watch<ActiveProfileProvider?>()?.active;
    // The external player owns a different session. Do not expose that
    // session from a restricted Home profile.
    final restricted = profile is PlexHomeProfile && profile.plexRestricted;
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 720;
            final columns = wide ? 4 : (constraints.maxWidth >= 310 ? 2 : 1);
            final inset = wide ? 36.0 : 16.0;
            final width = (constraints.maxWidth - inset * 2 - 12 * (columns - 1)) / columns;
            Widget section(String title, List<PlexFreeTv> targets) {
              final stations = targets == _stations;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.titleMedium),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (var i = 0; i < targets.length; i++)
                        SizedBox(
                          width: width,
                          child: _tile(
                            targets[i],
                            first: i % columns == 0,
                            last: (i + 1) % columns == 0,
                            up: i >= columns
                                ? targets[i - columns]
                                : stations ? PlexFreeTv.guide : _stations[_stations.length - columns + i],
                            down: i + columns < targets.length
                                ? targets[i + columns]
                                : stations ? _categories[i % columns] : null,
                          ),
                        ),
                    ],
                  ),
                ],
              );
            }

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(inset, wide ? 36 : 24, inset, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Live TV', style: text.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  if (restricted)
                    Text('Open Plex directly with your managed profile to check Live TV access.', style: text.bodyLarge)
                  else ...[
                    Text(
                      'Free channels with ads. Playback opens in Plex or your browser using its own profile.',
                      style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.78)),
                    ),
                    const SizedBox(height: 20),
                    _tile(PlexFreeTv.guide, first: true, last: true, down: _stations.first),
                    const SizedBox(height: 24),
                    section('Channel shortcuts', _stations),
                    const SizedBox(height: 24),
                    section('Browse by category', _categories),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _LinkHelp extends StatefulWidget {
  const _LinkHelp({required this.target});
  final PlexFreeTv target;

  @override
  State<_LinkHelp> createState() => _LinkHelpState();
}

class _LinkHelpState extends State<_LinkHelp> {
  bool _unavailable = false;

  Future<void> _launch() async {
    final ok = await openPlexApp();
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _unavailable = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final android = defaultTargetPlatform == TargetPlatform.android;
    return AlertDialog(
      scrollable: true,
      title: const Text('Couldn’t open this Live TV link'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _unavailable
                ? 'Install Plex on this TV, or scan to watch on another device.'
                : android
                    ? 'In the Plex app, select Live TV → Plex Channels. Or scan to open this link on another device.'
                    : 'Scan to open this link on another device.',
          ),
          const SizedBox(height: 16),
          QrImageView(data: widget.target.uri.toString(), size: 144, backgroundColor: Colors.white),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Back')),
        if (android && !_unavailable)
          FilledButton(autofocus: true, onPressed: _launch, child: const Text('Open Plex app')),
      ],
    );
  }
}
