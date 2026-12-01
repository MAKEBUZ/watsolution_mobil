import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:maplibre_gl_platform_interface/maplibre_gl_platform_interface.dart';
import 'package:watsolution_mobil/field/field_session.dart';
import 'package:watsolution_mobil/field/routes_screen.dart';

class TestMap extends Fake implements MapLibrePlatform {
  @override
  Widget buildView(
    Map<String, dynamic> params,
    OnPlatformViewCreatedCallback onCreated,
    Set<Factory<OneSequenceGestureRecognizer>>? gestures,
  ) => const SizedBox();
  @override
  void dispose() {}
}

class RouteSession extends FieldSession {
  Completer<dynamic> request = Completer<dynamic>();
  @override
  Future<dynamic> routeRequest(String method, String path, {dynamic data}) =>
      request.future;
}

void main() {
  testWidgets('loading, errors and retries preserve the native map instance', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final original = MapLibrePlatform.createInstance;
    var creations = 0;
    MapLibrePlatform.createInstance = () {
      creations++;
      return TestMap();
    };
    addTearDown(() => MapLibrePlatform.createInstance = original);
    final session = RouteSession()
      ..locked = false
      ..credentials = {
        'authorities': ['ROLE_ADMIN'],
      };
    await tester.pumpWidget(MaterialApp(home: RoutesScreen(session: session)));
    expect(creations, 1);
    session.request.completeError(StateError('load failed'));
    await tester.pumpAndSettle();
    expect(
      find.text('No se pudo completar la operación. Intenta nuevamente.'),
      findsOneWidget,
    );
    expect(creations, 1);
    session.request = Completer<dynamic>();
    await tester.ensureVisible(find.byTooltip('Buscar viviendas'));
    await tester.tap(find.byTooltip('Buscar viviendas'));
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(creations, 1);
    session.request.complete({'items': [], 'total': 0});
    await tester.pumpAndSettle();
    expect(creations, 1);
    final compactHeight = tester
        .getSize(find.byKey(const ValueKey('routes-map')))
        .height;
    await tester.tap(find.byTooltip('Ampliar mapa'));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const ValueKey('routes-map'))).height,
      greaterThan(compactHeight),
    );
    expect(find.byTooltip('Acercar mapa'), findsOneWidget);
    expect(find.byTooltip('Alejar mapa'), findsOneWidget);
    expect(creations, 1);
    await tester.tap(find.byTooltip('Reducir mapa'));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const ValueKey('routes-map'))).height,
      compactHeight,
    );
    expect(creations, 1);
    await tester.pumpWidget(const SizedBox());
    session.dispose();
  });
}
