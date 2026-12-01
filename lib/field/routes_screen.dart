import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'field_session.dart';

class RoutesScreen extends StatefulWidget {
  final FieldSession session;
  const RoutesScreen({super.key, required this.session});
  @override
  State<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends State<RoutesScreen> {
  final search = TextEditingController();
  final selected = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> people = [];
  Map<String, dynamic>? plan;
  MapLibreMapController? map;
  bool busy = false, styleReady = false;
  bool expandedMap = false;
  final scroll = ScrollController();
  String? error;
  int page = 0, total = 0;
  static const size = 8;
  bool located(Map p) =>
      p['address']?['latitude'] != null && p['address']?['longitude'] != null;
  String address(Map p) => ['street', 'houseNumber', 'neighborhood', 'city']
      .map((k) => p['address']?[k])
      .where((v) => v != null && '$v'.isNotEmpty)
      .join(', ');
  double number(dynamic v) => v is num ? v.toDouble() : double.parse('$v');
  @override
  void initState() {
    super.initState();
    widget.session.addListener(sessionChanged);
    if (widget.session.isAdmin && !widget.session.locked) load();
  }

  void sessionChanged() {
    if (!mounted || (!widget.session.locked && widget.session.isAdmin)) return;
    setState(() {
      people = [];
      selected.clear();
      plan = null;
    });
  }

  @override
  void dispose() {
    widget.session.removeListener(sessionChanged);
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy || widget.session.locked || !widget.session.isAdmin) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e is DioException
              ? (e.response?.data is Map
                        ? e.response?.data['message']?.toString()
                        : null) ??
                    'No se pudo conectar. Los recorridos requieren internet.'
              : 'No se pudo completar la operación. Intenta nuevamente.';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> load() => run(() async {
    final query = Uri(
      queryParameters: {
        'page': '$page',
        'size': '$size',
        'search': search.text.trim(),
        'sort': 'fullName,asc',
      },
    ).query;
    final data = await widget.session.routeRequest('GET', '/api/people?$query');
    if (!mounted) return;
    setState(() {
      people = (data['items'] as List)
          .map((p) => Map<String, dynamic>.from(p as Map))
          .toList();
      total = data['total'] as int;
    });
    await paintMap();
  });
  Future<void> paintMap() async {
    final controller = map;
    if (!mounted || !styleReady || controller == null) return;
    final points = <LatLng>[];
    final labels = <Map<String, dynamic>>[];
    if (plan != null) {
      for (final s in plan!['stops']) {
        labels.add({
          'personId': s['personId'],
          'name': s['name'],
          'address': s['address'],
        });
        points.add(
          LatLng(number(s['coordinates'][1]), number(s['coordinates'][0])),
        );
      }
    } else {
      for (final p in selected.where(located)) {
        labels.add({
          'personId': p['id'],
          'name': p['fullName'],
          'address': address(p),
        });
        points.add(
          LatLng(
            number(p['address']['latitude']),
            number(p['address']['longitude']),
          ),
        );
      }
    }
    await controller.clearCircles();
    await controller.clearLines();
    for (var i = 0; i < points.length; i++) {
      await controller.addCircle(
        CircleOptions(
          geometry: points[i],
          circleRadius: 11,
          circleColor: '#176b61',
          circleStrokeColor: '#ffffff',
          circleStrokeWidth: 3,
        ),
        labels[i],
      );
    }
    if (plan != null) {
      final line = (plan!['geometry']['coordinates'] as List)
          .map((p) => LatLng(number(p[1]), number(p[0])))
          .toList();
      await controller.addLine(
        LineOptions(geometry: line, lineColor: '#176b61', lineWidth: 5),
      );
      points.addAll(line);
    }
    if (points.length == 1) {
      await controller.animateCamera(
        CameraUpdate.newLatLngZoom(points.first, 16),
      );
    } else if (points.isNotEmpty) {
      final lat = points.map((p) => p.latitude),
          lng = points.map((p) => p.longitude);
      await controller.animateCamera(
        CameraUpdate.newLatLngBounds(
          LatLngBounds(
            southwest: LatLng(lat.reduce(math.min), lng.reduce(math.min)),
            northeast: LatLng(lat.reduce(math.max), lng.reduce(math.max)),
          ),
          left: 35,
          right: 35,
          top: 35,
          bottom: 35,
        ),
      );
    }
  }

  void toggle(Map<String, dynamic> p) {
    if (busy) return;
    setState(() {
      plan = null;
      final index = selected.indexWhere((s) => s['id'] == p['id']);
      if (index >= 0) {
        selected.removeAt(index);
      } else if (selected.length < 25) {
        selected.add(p);
      } else {
        error = 'Selecciona como máximo 25 viviendas.';
      }
    });
    run(paintMap);
  }

  void showPoint(Circle circle) {
    if (!mounted || widget.session.locked || !widget.session.isAdmin) return;
    final data = circle.data;
    if (data == null) return;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${data['name']}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Text('${data['address']}'),
            const SizedBox(height: 12),
            const Text(
              'El punto corresponde a las coordenadas guardadas de esta vivienda.',
            ),
            TextButton.icon(
              icon: const Icon(Icons.edit_location_alt_outlined),
              label: const Text('Revisar o corregir ubicación'),
              onPressed: busy
                  ? null
                  : () {
                      Navigator.pop(context);
                      final matches = selected.where(
                        (p) => p['id'] == data['personId'],
                      );
                      if (matches.isNotEmpty) locate(matches.first);
                    },
            ),
          ],
        ),
      ),
    );
  }

  void selectPage() {
    if (busy) return;
    setState(() {
      plan = null;
      for (final person in people.where(located)) {
        if (selected.length >= 25) break;
        if (!selected.any((p) => p['id'] == person['id'])) {
          selected.add(person);
        }
      }
    });
    run(paintMap);
  }

  void clearSelection() {
    if (busy) return;
    setState(() {
      selected.clear();
      plan = null;
    });
    run(paintMap);
  }

  void move(int index, int delta) {
    if (busy) return;
    setState(() {
      final stop = selected.removeAt(index);
      selected.insert(index + delta, stop);
      plan = null;
    });
    run(paintMap);
  }

  Future<void> generate() => run(() async {
    final data = await widget.session.routeRequest(
      'POST',
      '/api/admin/routes/plan',
      data: {'personIds': selected.map((p) => p['id']).toList()},
    );
    if (!mounted) return;
    setState(() => plan = Map<String, dynamic>.from(data));
    await paintMap();
  });
  Future<void> locate(Map<String, dynamic> person) async {
    List<dynamic> candidates = [];
    await run(() async {
      candidates = List.from(
        await widget.session.routeRequest(
          'GET',
          '/api/admin/routes/people/${person['id']}/geocode',
        ),
      );
    });
    if (!mounted) return;
    final latitude = TextEditingController(
      text: person['address']?['latitude']?.toString() ?? '',
    );
    final longitude = TextEditingController(
      text: person['address']?['longitude']?.toString() ?? '',
    );
    final result = await showModalBottomSheet<Map<String, double>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          24,
          24,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Ubicar: ${person['fullName']}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Text(address(person)),
              Text(
                'Barrio registrado: ${person['address']?['neighborhood'] ?? 'Sin registrar'}',
              ),
              Text(
                'Ciudad registrada: ${person['address']?['city'] ?? 'Sin registrar'}',
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'Las coincidencias son aproximadas: pueden señalar una calle o barrio, no la vivienda. Selecciona una, revisa las coordenadas y confirma solo si corresponden a la dirección.',
                ),
              ),
              if (candidates.isEmpty)
                const Text('No hay coincidencias disponibles.'),
              for (final c in candidates)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${c['label']}'),
                  subtitle: Text('${c['latitude']}, ${c['longitude']}'),
                  trailing: const Icon(Icons.check_circle_outline),
                  onTap: () {
                    latitude.text = '${c['latitude']}';
                    longitude.text = '${c['longitude']}';
                  },
                ),
              TextField(
                controller: latitude,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Latitud (-90 a 90)',
                ),
              ),
              TextField(
                controller: longitude,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Longitud (-180 a 180)',
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () {
                  final lat = double.tryParse(
                        latitude.text.replaceAll(',', '.'),
                      ),
                      lng = double.tryParse(
                        longitude.text.replaceAll(',', '.'),
                      );
                  if (lat == null ||
                      lng == null ||
                      !lat.isFinite ||
                      !lng.isFinite ||
                      lat.abs() > 90 ||
                      lng.abs() > 180) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Revisa la latitud y longitud.'),
                      ),
                    );
                    return;
                  }
                  Navigator.pop(context, {'latitude': lat, 'longitude': lng});
                },
                child: const Text('Confirmar coordenadas'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ),
      ),
    );
    // Controllers remain alive until the bottom sheet's closing animation ends.
    await Future<void>.delayed(const Duration(milliseconds: 350));
    latitude.dispose();
    longitude.dispose();
    if (result == null || !mounted) return;
    await run(() async {
      await widget.session.routeRequest(
        'PUT',
        '/api/admin/routes/people/${person['id']}/location',
        data: result,
      );
      if (!mounted) return;
      setState(() {
        person['address'] = {
          ...Map<String, dynamic>.from(person['address']),
          ...result,
        };
        for (final p in selected.where((p) => p['id'] == person['id'])) {
          p['address'] = person['address'];
        }
        plan = null;
      });
      await paintMap();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.session.locked || !widget.session.isAdmin) {
      return const Scaffold(
        body: Center(child: Text('Acceso exclusivo para administradores.')),
      );
    }
    return PopScope(
      canPop: !expandedMap,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && expandedMap) setState(() => expandedMap = false);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Mapa y recorridos')),
        body: LayoutBuilder(
          builder: (context, constraints) => ListView(
            controller: scroll,
            physics: expandedMap ? const NeverScrollableScrollPhysics() : null,
            padding: expandedMap ? EdgeInsets.zero : const EdgeInsets.all(16),
            children: [
              expandedMap
                  ? const SizedBox.shrink()
                  : const Text(
                      'Ubica viviendas y prepara tu jornada',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
              SizedBox(height: expandedMap ? 0 : 12),
              // Keep these slots stable: inserting children ahead of a native map
              // destroys its platform view and can trigger a style-load loop.
              error != null && !expandedMap
                  ? Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
              busy && !expandedMap
                  ? const LinearProgressIndicator()
                  : const SizedBox.shrink(),
              SizedBox(
                key: const ValueKey('routes-map'),
                height: expandedMap ? constraints.maxHeight : 340,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      MapLibreMap(
                        zoomGesturesEnabled: true,
                        initialCameraPosition: const CameraPosition(
                          target: LatLng(1.2136, -77.2811),
                          zoom: 13,
                        ),
                        styleString:
                            'https://basemaps.cartocdn.com/gl/positron-gl-style/style.json',
                        onMapCreated: (controller) {
                          styleReady = false;
                          map = controller;
                          controller.onCircleTapped.add(showPoint);
                        },
                        onStyleLoadedCallback: () {
                          styleReady = true;
                          run(paintMap);
                        },
                      ),
                      Positioned(
                        bottom: 16,
                        left: 12,
                        right: 76,
                        child: IgnorePointer(
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Text(
                                selected.isEmpty
                                    ? 'Selecciona usuarios abajo para ver sus direcciones en el mapa.'
                                    : '${selected.length} direcciones seleccionadas',
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 12,
                        right: 12,
                        child: Card(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: expandedMap
                                    ? 'Reducir mapa'
                                    : 'Ampliar mapa',
                                icon: Icon(
                                  expandedMap
                                      ? Icons.fullscreen_exit
                                      : Icons.fullscreen,
                                ),
                                onPressed: () {
                                  scroll.jumpTo(0);
                                  setState(() => expandedMap = !expandedMap);
                                },
                              ),
                              IconButton(
                                tooltip: 'Acercar mapa',
                                icon: const Icon(Icons.add),
                                onPressed: () async {
                                  final controller = map;
                                  if (styleReady && controller != null) {
                                    await run(() async {
                                      await controller.animateCamera(
                                        CameraUpdate.zoomIn(),
                                      );
                                    });
                                  }
                                },
                              ),
                              IconButton(
                                tooltip: 'Alejar mapa',
                                icon: const Icon(Icons.remove),
                                onPressed: () async {
                                  final controller = map;
                                  if (styleReady && controller != null) {
                                    await run(() async {
                                      await controller.animateCamera(
                                        CameraUpdate.zoomOut(),
                                      );
                                    });
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  '© OpenStreetMap · © CARTO | Nominatim · OSRM',
                  style: TextStyle(fontSize: 11),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: search,
                      decoration: const InputDecoration(
                        labelText: 'Nombre, documento o suscriptor',
                      ),
                      onSubmitted: (_) {
                        if (!busy) {
                          page = 0;
                          load();
                        }
                      },
                    ),
                  ),
                  IconButton(
                    onPressed: busy
                        ? null
                        : () {
                            page = 0;
                            load();
                          },
                    icon: const Icon(Icons.search),
                    tooltip: 'Buscar viviendas',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Selecciona usuarios · ${selected.length}/25',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Text(
                'Toca una tarjeta para agregar o quitar al usuario. Solo los seleccionados aparecen en el mapa.',
              ),
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    onPressed:
                        busy ||
                            selected.length >= 25 ||
                            !people.any(
                              (p) =>
                                  located(p) &&
                                  !selected.any((s) => s['id'] == p['id']),
                            )
                        ? null
                        : selectPage,
                    icon: const Icon(Icons.playlist_add_check),
                    label: const Text('Seleccionar esta página'),
                  ),
                  TextButton.icon(
                    onPressed: busy || selected.isEmpty ? null : clearSelection,
                    icon: const Icon(Icons.clear_all),
                    label: const Text('Quitar todos'),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final p in selected)
                    InputChip(
                      label: Text('${p['fullName']}'),
                      onDeleted: busy ? null : () => toggle(p),
                      deleteButtonTooltipMessage: 'Quitar usuario',
                    ),
                ],
              ),
              for (final p in people)
                Card(
                  color: selected.any((s) => s['id'] == p['id'])
                      ? Theme.of(context).colorScheme.secondaryContainer
                      : null,
                  child: Column(
                    children: [
                      CheckboxListTile(
                        controlAffinity: ListTileControlAffinity.leading,
                        value: selected.any((s) => s['id'] == p['id']),
                        onChanged: busy || !located(p)
                            ? null
                            : (_) => toggle(p),
                        title: Text('${p['fullName']}'),
                        subtitle: Text(
                          [
                            if (p['subscriberNumber'] != null)
                              'Suscriptor ${p['subscriberNumber']}',
                            address(p),
                            if (!located(p))
                              'Primero ubica esta vivienda para seleccionarla.',
                          ].where((s) => s.isNotEmpty).join('\n'),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: busy || p['address'] == null
                              ? null
                              : () => locate(p),
                          icon: const Icon(Icons.location_on_outlined),
                          label: Text(
                            located(p)
                                ? 'Revisar ubicación'
                                : 'Ubicar vivienda',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (!busy && people.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('No se encontraron viviendas.'),
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: busy || page == 0
                        ? null
                        : () {
                            page--;
                            load();
                          },
                    child: const Text('Anterior'),
                  ),
                  Text('${page + 1} / ${math.max(1, (total / size).ceil())}'),
                  TextButton(
                    onPressed: busy || (page + 1) * size >= total
                        ? null
                        : () {
                            page++;
                            load();
                          },
                    child: const Text('Siguiente'),
                  ),
                ],
              ),
              const Divider(),
              Text(
                'Recorrido · ${selected.length}/25 viviendas',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'La primera selección es el inicio y la última es el destino. Se ordenarán las paradas intermedias para un recorrido en vehículo.',
                ),
              ),
              for (var i = 0; i < selected.length; i++)
                ListTile(
                  leading: CircleAvatar(child: Text('${i + 1}')),
                  title: Text('${selected[i]['fullName']}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: busy || i == 0 ? null : () => move(i, -1),
                        icon: const Icon(Icons.keyboard_arrow_up),
                        tooltip: 'Mover parada arriba',
                      ),
                      IconButton(
                        onPressed: busy || i == selected.length - 1
                            ? null
                            : () => move(i, 1),
                        icon: const Icon(Icons.keyboard_arrow_down),
                        tooltip: 'Mover parada abajo',
                      ),
                      IconButton(
                        onPressed: busy ? null : () => toggle(selected[i]),
                        icon: const Icon(Icons.close),
                        tooltip: 'Retirar parada',
                      ),
                    ],
                  ),
                ),
              FilledButton.icon(
                onPressed: busy || selected.length < 2 ? null : generate,
                icon: const Icon(Icons.route),
                label: const Text('Generar recorrido'),
              ),
              if (plan != null) ...[
                const SizedBox(height: 20),
                Text(
                  '${(number(plan!['distance']) / 1000).toStringAsFixed(1)} km · ${(number(plan!['duration']) / 60).ceil()} min estimados',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Text(
                  'Tiempo de conducción, sin visitas ni tráfico en tiempo real.',
                ),
                for (final s in plan!['stops'])
                  ListTile(
                    leading: CircleAvatar(
                      child: Text('${(s['order'] as num).toInt() + 1}'),
                    ),
                    title: Text('${s['name']}'),
                    subtitle: Text('${s['address']}'),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
