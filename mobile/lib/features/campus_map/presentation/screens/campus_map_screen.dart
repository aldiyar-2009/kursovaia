import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:studyplan/core/theme/app_theme.dart';
import 'package:studyplan/core/theme/theme_ext.dart';
import 'package:studyplan/core/utils/open_url.dart';
import 'package:studyplan/l10n/generated/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

/// Reference points of the AITU campus (EXPO, Astana).
enum _CampusPlace {
  main(LatLng(51.0907, 71.4184)),
  labs(LatLng(51.0913, 71.4192)),
  library(LatLng(51.0902, 71.4176)),
  sport(LatLng(51.0898, 71.4195));

  const _CampusPlace(this.point);
  final LatLng point;

  String title(AppLocalizations l10n) => switch (this) {
        main => l10n.map_mainTitle,
        labs => l10n.map_labsTitle,
        library => l10n.map_libraryTitle,
        sport => l10n.map_sportTitle,
      };

  String description(AppLocalizations l10n) => switch (this) {
        main => l10n.map_mainDesc,
        labs => l10n.map_labsDesc,
        library => l10n.map_libraryDesc,
        sport => l10n.map_sportDesc,
      };
}

/// Standard OpenStreetMap tiles: no API key. The tile usage policy
/// (operations.osmfoundation.org/policies/tiles) allows apps that identify
/// themselves with a User-Agent (native) or a Referer (web), show the
/// attribution and do not bulk-download; a request with neither gets a
/// "403 Access blocked" tile. CARTO basemaps, used here before, now answer
/// with "API key required" tiles.
const osmTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

/// Required by the OSM licence (ODbL); not translated.
const mapAttribution = '© OpenStreetMap contributors';
const mapCopyrightUrl = 'https://www.openstreetmap.org/copyright';

/// Interactive room map of AITU with floor plans: a third-party website. It
/// is only opened in the browser; nothing of it is bundled with the app.
const roomMapUrl = 'https://yuujiso.github.io/aitumap/';

/// Android applicationId, sent in the tile User-Agent on native platforms.
const _userAgentPackageName = 'com.studyplan.studyplan';

class CampusMapScreen extends StatefulWidget {
  const CampusMapScreen({super.key, this.tileProvider, this.openUrl});

  /// Overrides tile loading (tests); defaults to [NetworkTileProvider].
  @visibleForTesting
  final TileProvider? tileProvider;

  /// Opens a link in the browser (tests); defaults to [openExternalUrl].
  @visibleForTesting
  final void Function(String url)? openUrl;

  @override
  State<CampusMapScreen> createState() => _CampusMapScreenState();
}

class _CampusMapScreenState extends State<CampusMapScreen> {
  static const _center = LatLng(51.0907, 71.4184);

  /// True after a tile failed to load (offline / blocked host) and until a
  /// tile loads successfully again.
  bool _tilesFailed = false;

  /// Bumped by "Retry": a new key makes the tile layer request tiles again.
  int _reload = 0;

  void _retry() => setState(() {
        _tilesFailed = false;
        _reload++;
      });

  void _setTilesFailed(bool value) {
    if (_tilesFailed == value) return;
    // Tile callbacks may fire during build/layout; defer the rebuild.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _tilesFailed != value) {
        setState(() => _tilesFailed = value);
      }
    });
  }

  void _openRoomMap() {
    final open = widget.openUrl;
    if (open != null) {
      open(roomMapUrl);
    } else {
      openExternalUrl(context, roomMapUrl);
    }
  }

  void _showPlace(BuildContext context, _CampusPlace place) {
    final l10n = context.l10n;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(place.title(l10n), style: ctx.text.titleMedium),
              const SizedBox(height: 8),
              Text(
                place.description(l10n),
                style: ctx.text.bodyMedium!
                    .copyWith(color: ctx.palette.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        FlutterMap(
          options: MapOptions(
            initialCenter: _center,
            initialZoom: 16.5,
            maxZoom: 20,
            backgroundColor: palette.surfaceMuted,
          ),
          children: [
            TileLayer(
              key: ValueKey(_reload),
              urlTemplate: osmTileUrl,
              maxNativeZoom: 19,
              userAgentPackageName: _userAgentPackageName,
              tileProvider: widget.tileProvider,
              errorTileCallback: (_, _, _) => _setTilesFailed(true),
              tileBuilder: (context, tileWidget, tile) {
                if (_tilesFailed && tile.readyToDisplay && !tile.loadError) {
                  _setTilesFailed(false);
                }
                // OSM has a single light style: darken it for the dark theme.
                return isDark
                    ? darkModeTileBuilder(context, tileWidget, tile)
                    : tileWidget;
              },
            ),
            MarkerLayer(
              markers: [
                for (final place in _CampusPlace.values)
                  Marker(
                    point: place.point,
                    width: 44,
                    height: 44,
                    child: Semantics(
                      button: true,
                      label: place.title(l10n),
                      child: GestureDetector(
                        onTap: () => _showPlace(context, place),
                        child: Center(
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: palette.primary,
                              shape: BoxShape.circle,
                              border:
                                  Border.all(color: palette.surface, width: 2),
                            ),
                            child: Icon(
                              Icons.school_outlined,
                              color: palette.onPrimary,
                              size: 16,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
        Positioned(
          top: 16,
          left: 16,
          right: 16,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: palette.border),
                    ),
                    child: Text(l10n.map_hint, style: context.text.bodySmall),
                  ),
                  const SizedBox(height: 8),
                  _RoomMapLink(onTap: _openRoomMap),
                  if (_tilesFailed) ...[
                    const SizedBox(height: 8),
                    _TilesFailedPanel(
                      onRetry: _retry,
                      places: [
                        for (final place in _CampusPlace.values)
                          (
                            title: place.title(l10n),
                            description: place.description(l10n),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        Positioned(
          right: 8,
          bottom: 8,
          child: GestureDetector(
            onTap: () => launchUrl(Uri.parse(mapCopyrightUrl),
                mode: LaunchMode.externalApplication),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: palette.surface.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: palette.border),
              ),
              child: Text(
                mapAttribution,
                style: context.text.labelSmall!
                    .copyWith(color: palette.textSecondary, fontSize: 10),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// «Карта аудиторий (поэтажные планы)»: opens the third-party room map in
/// the browser and says that it is not part of the app.
class _RoomMapLink extends StatelessWidget {
  const _RoomMapLink({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    const radius = BorderRadius.all(Radius.circular(AppRadius.md));
    return Semantics(
      button: true,
      child: Material(
        key: const ValueKey('map_rooms_link'),
        color: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: palette.border),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(l10n.map_roomsTitle, style: context.text.titleSmall),
                      const SizedBox(height: 2),
                      Text(
                        l10n.map_roomsHint,
                        style: context.text.bodySmall!.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.open_in_new,
                  size: 18,
                  color: palette.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown when the basemap could not be loaded: says so, offers a retry and
/// lists the buildings, so the screen stays useful without tiles.
class _TilesFailedPanel extends StatelessWidget {
  const _TilesFailedPanel({required this.onRetry, required this.places});

  final VoidCallback onRetry;
  final List<({String title, String description})> places;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.cloud_off_outlined,
                  size: 16, color: palette.textSecondary),
              const SizedBox(width: 8),
              Expanded(
                child:
                    Text(l10n.map_offlineNote, style: context.text.titleSmall),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            l10n.map_offlineHint,
            style:
                context.text.bodySmall!.copyWith(color: palette.textSecondary),
          ),
          const SizedBox(height: 8),
          for (final place in places)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text.rich(
                TextSpan(
                  text: place.title,
                  style: context.text.bodySmall!
                      .copyWith(fontWeight: FontWeight.w600),
                  children: [
                    TextSpan(
                      text: ' — ${place.description}',
                      style: context.text.bodySmall!.copyWith(
                        color: palette.textSecondary,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: onRetry,
              child: Text(l10n.common_retry),
            ),
          ),
        ],
      ),
    );
  }
}
