import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyplan/core/theme/app_theme.dart';
import 'package:studyplan/features/campus_map/presentation/screens/campus_map_screen.dart';
import 'package:studyplan/l10n/generated/app_localizations.dart';

/// Every tile is an undecodable image, i.e. behaves like a failed download.
class _FailingTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(Uint8List(0));
}

/// Never touches the network: tiles stay pending.
class _SilentTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      const _PendingImage();
}

class _PendingImage extends ImageProvider<_PendingImage> {
  const _PendingImage();

  @override
  Future<_PendingImage> obtainKey(ImageConfiguration configuration) =>
      Future.value(this);

  @override
  ImageStreamCompleter loadImage(_PendingImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(Completer<ImageInfo>().future);
}

Future<void> _pump(
  WidgetTester tester, {
  required ThemeData theme,
  TileProvider? tileProvider,
  void Function(String url)? openUrl,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: theme,
    locale: const Locale('ru'),
    supportedLocales: const [Locale('ru'), Locale('en'), Locale('kk')],
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Scaffold(
      body: CampusMapScreen(
        tileProvider: tileProvider ?? _SilentTileProvider(),
        openUrl: openUrl,
      ),
    ),
  ));
  await tester.pump();
}

void main() {
  testWidgets('uses a basemap that needs no API key, in both themes',
      (tester) async {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      await _pump(tester, theme: theme);
      final layer = tester.widget<TileLayer>(find.byType(TileLayer));
      expect(layer.urlTemplate, 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');
      // CARTO basemaps answer with «API key required» tiles.
      expect(layer.urlTemplate, isNot(contains('cartocdn')));
      expect(layer.urlTemplate, isNot(contains('{r}')));
      // OSM serves tiles up to zoom 19; identifies the app on native.
      expect(layer.maxNativeZoom, 19);
    }
  });

  testWidgets('shows the OSM attribution and all four markers',
      (tester) async {
    await _pump(tester, theme: AppTheme.light());
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    expect(find.byIcon(Icons.school_outlined), findsNWidgets(4));
    expect(find.text('Не удалось загрузить карту'), findsNothing);
  });

  testWidgets('room map: a link to the third-party site, opened in the '
      'browser', (tester) async {
    final opened = <String>[];
    await _pump(tester, theme: AppTheme.light(), openUrl: opened.add);
    expect(find.text('Карта аудиторий (поэтажные планы)'), findsOneWidget);
    expect(find.text('Сторонний сайт, откроется в браузере'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('map_rooms_link')));
    await tester.pump();
    expect(opened, ['https://yuujiso.github.io/aitumap/']);
    expect(roomMapUrl, 'https://yuujiso.github.io/aitumap/');
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed tiles: a clear message, the buildings list and a retry',
      (tester) async {
    await _pump(
      tester,
      theme: AppTheme.light(),
      tileProvider: _FailingTileProvider(),
    );
    // Let the image decoder reject the empty bytes.
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
    await tester.pump();
    expect(find.text('Не удалось загрузить карту'), findsOneWidget);
    expect(find.byIcon(Icons.school_outlined), findsNWidgets(4));
    // The screen stays useful: buildings are listed and loading can be retried.
    expect(find.textContaining('Главный корпус (C1)', findRichText: true), findsOneWidget);
    expect(find.textContaining('Спорткомплекс и фудкорт', findRichText: true), findsOneWidget);
    expect(find.text('Повторить'), findsOneWidget);

    await tester.tap(find.text('Повторить'));
    await tester.pump();
    expect(find.text('Не удалось загрузить карту'), findsNothing);
  });
}
