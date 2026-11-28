// CryptoPulse (Flutter) - version minima para la comparativa de rendimiento.
// Misma prueba que la app SwiftUI: 10 activos, frecuencia por activo
// (En vivo / 10 / 30 / 60 Hz), duracion 15/30/60 s, y se miden FPS promedio,
// FPS minimo, % de jank y eventos por segundo.
// Sin dependencias externas: solo dart:io (WebSocket) y el SDK de Flutter.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Un cuadro se considera "jank" si tarda mas de 1.5 veces el intervalo ideal
/// de 60 Hz (16.67 ms). DEBE ser el mismo criterio que usa el medidor de SwiftUI.
const double kJankThresholdMs = 25.0;

const List<String> kSymbols = [
  'BTC', 'ETH', 'BNB', 'SOL', 'XRP', 'ADA', 'DOGE', 'AVAX', 'DOT', 'LINK',
];

const Map<String, double> kBasePrice = {
  'BTC': 67000, 'ETH': 3400, 'BNB': 580, 'SOL': 160, 'XRP': 0.52,
  'ADA': 0.45, 'DOGE': 0.15, 'AVAX': 36, 'DOT': 7.2, 'LINK': 14.5,
};

class Quote {
  final double price;
  final double changePct;
  const Quote(this.price, this.changePct);
}

/// Un notificador por activo: solo se reconstruye la fila que cambia
/// (equivalente a un @Published por activo en SwiftUI).
class MarketModel {
  final Map<String, ValueNotifier<Quote>> quotes = {
    for (final s in kSymbols) s: ValueNotifier<Quote>(Quote(kBasePrice[s]!, 0)),
  };
  final Map<String, double> _open = {
    for (final s in kSymbols) s: kBasePrice[s]!,
  };
  final Random _rng = Random();

  int events = 0;
  final List<Timer> _timers = [];
  WebSocket? _socket;
  String sourceLabel = 'Detenido';

  void _emitSimulated(String s) {
    final current = quotes[s]!.value.price;
    final next = current * (1 + (_rng.nextDouble() - 0.5) * 0.0016);
    final pct = (next - _open[s]!) / _open[s]! * 100;
    quotes[s]!.value = Quote(next, pct);
    events++;
  }

  /// hz > 0: simulado a hz eventos por segundo por activo. hz == 0: En vivo.
  Future<void> start(int hz) async {
    stop();
    events = 0;
    if (hz > 0) {
      sourceLabel = 'Simulado $hz Hz por activo';
      final ms = max(1, (1000 / hz).round());
      for (final s in kSymbols) {
        _timers.add(Timer.periodic(Duration(milliseconds: ms), (_) => _emitSimulated(s)));
      }
      return;
    }
    // En vivo: WebSocket publico de Binance con respaldo simulado a 1 Hz.
    final streams = kSymbols.map((s) => '${s.toLowerCase()}usdt@ticker').join('/');
    final hosts = ['stream.binance.com:9443', 'data-stream.binance.vision'];
    for (final host in hosts) {
      try {
        final ws = await WebSocket.connect('wss://$host/stream?streams=$streams')
            .timeout(const Duration(seconds: 5));
        _socket = ws;
        sourceLabel = 'En vivo (Binance)';
        ws.listen(_onMessage, onError: (_) => _fallback(), onDone: () {});
        return;
      } catch (_) {
        // intenta el siguiente host
      }
    }
    _fallback();
  }

  void _fallback() {
    if (_timers.isNotEmpty) return;
    sourceLabel = 'Sin internet: datos simulados (1 Hz)';
    for (final s in kSymbols) {
      _timers.add(Timer.periodic(const Duration(seconds: 1), (_) => _emitSimulated(s)));
    }
  }

  void _onMessage(dynamic raw) {
    try {
      final data = (jsonDecode(raw as String) as Map<String, dynamic>)['data']
          as Map<String, dynamic>;
      final sym = (data['s'] as String).replaceAll('USDT', '');
      final q = quotes[sym];
      if (q == null) return;
      q.value = Quote(double.parse(data['c'] as String), double.parse(data['P'] as String));
      events++;
    } catch (_) {}
  }

  void stop() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    _socket?.close();
    _socket = null;
  }
}

class Result {
  final double avgFps;
  final double minFps;
  final double jankPct;
  final double eventsPerSec;
  final int frames;
  const Result(this.avgFps, this.minFps, this.jankPct, this.eventsPerSec, this.frames);
}

/// Mide FPS pidiendo un callback por cada vsync (equivalente a CADisplayLink).
/// Misma lógica que PerformanceMonitor.swift: FPS promedio = cuadros / tiempo,
/// FPS mínimo = el menor FPS de las ventanas de 0.5 s, jank = cuadros que
/// tardan más de 1.5 veces el intervalo esperado (16.67 ms a 60 Hz).
class FrameMonitor {
  bool _running = false;
  Duration? _last;
  Duration? _recordStart;
  Duration? _windowStart;
  int _windowFrames = 0;
  int _frames = 0;
  int _jank = 0;
  double _minFps = double.infinity;
  Duration? _end;

  void start() {
    _last = null;
    _recordStart = null;
    _windowStart = null;
    _windowFrames = 0;
    _frames = 0;
    _jank = 0;
    _minFps = double.infinity;
    _end = null;
    _running = true;
    SchedulerBinding.instance.scheduleFrameCallback(_onFrame);
  }

  void _onFrame(Duration ts) {
    if (!_running) return;
    _windowStart ??= ts;
    if (_last != null) {
      _recordStart ??= _last;
      final deltaMs = (ts - _last!).inMicroseconds / 1000.0;
      _frames++;
      if (deltaMs > kJankThresholdMs) _jank++;
    }
    _last = ts;
    _end = ts;
    _windowFrames++;
    final elapsed = (ts - _windowStart!).inMicroseconds / 1e6;
    if (elapsed >= 0.5) {
      if (_recordStart != null) {
        _minFps = min(_minFps, _windowFrames / elapsed);
      }
      _windowFrames = 0;
      _windowStart = ts;
    }
    SchedulerBinding.instance.scheduleFrameCallback(_onFrame);
  }

  Result stop(int events, int seconds) {
    _running = false;
    if (_recordStart == null || _end == null || _frames == 0) {
      return const Result(0, 0, 0, 0, 0);
    }
    final elapsed = (_end! - _recordStart!).inMicroseconds / 1e6;
    final avg = elapsed > 0 ? _frames / elapsed : 0.0;
    return Result(
      avg,
      _minFps.isFinite ? _minFps : avg,
      _jank / _frames * 100,
      events / seconds,
      _frames,
    );
  }
}

void main() => runApp(const CryptoPulseApp());

class CryptoPulseApp extends StatelessWidget {
  const CryptoPulseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CryptoPulse Flutter',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: const BenchmarkPage(),
    );
  }
}

class BenchmarkPage extends StatefulWidget {
  const BenchmarkPage({super.key});

  @override
  State<BenchmarkPage> createState() => _BenchmarkPageState();
}

class _BenchmarkPageState extends State<BenchmarkPage> {
  final MarketModel market = MarketModel();
  final FrameMonitor monitor = FrameMonitor();

  int hz = 60; // 0 = En vivo
  int seconds = 30;
  bool showList = true;
  bool running = false;
  int remaining = 0;
  Result? result;
  String? log;

  Future<void> _run() async {
    setState(() {
      running = true;
      remaining = seconds;
      result = null;
    });
    await market.start(hz);
    monitor.start();
    for (var i = 0; i < seconds; i++) {
      await Future<void>.delayed(const Duration(seconds: 1));
      if (!mounted) return;
      setState(() => remaining = seconds - i - 1);
    }
    final r = monitor.stop(market.events, seconds);
    market.stop();
    final label = hz == 0 ? 'En vivo' : '$hz Hz';
    final line = 'FLUTTER | $label | ${seconds}s | lista ${showList ? 'visible' : 'oculta'} | FPS prom ${r.avgFps.toStringAsFixed(1)}'
        ' | FPS min ${r.minFps.toStringAsFixed(1)} | jank ${r.jankPct.toStringAsFixed(1)}%'
        ' | ${r.eventsPerSec.toStringAsFixed(0)} ev/s';
    debugPrint(line);
    setState(() {
      running = false;
      result = r;
      log = line;
    });
  }

  @override
  void dispose() {
    market.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('CryptoPulse · Flutter')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButton<int>(
                      isExpanded: true,
                      value: hz,
                      items: const [
                        DropdownMenuItem(value: 0, child: Text('En vivo')),
                        DropdownMenuItem(value: 10, child: Text('10 Hz')),
                        DropdownMenuItem(value: 30, child: Text('30 Hz')),
                        DropdownMenuItem(value: 60, child: Text('60 Hz')),
                      ],
                      onChanged: running ? null : (v) => setState(() => hz = v!),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButton<int>(
                      isExpanded: true,
                      value: seconds,
                      items: const [
                        DropdownMenuItem(value: 15, child: Text('15 s')),
                        DropdownMenuItem(value: 30, child: Text('30 s')),
                        DropdownMenuItem(value: 60, child: Text('60 s')),
                      ],
                      onChanged: running ? null : (v) => setState(() => seconds = v!),
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: running ? null : _run,
                    child: Text(running ? '${remaining}s' : 'Iniciar'),
                  ),
                ],
              ),
            ),
            SwitchListTile(
              dense: true,
              title: const Text('Mostrar lista de precios'),
              subtitle: const Text('Apagada: se procesan los eventos sin dibujar las filas'),
              value: showList,
              onChanged: running ? null : (v) => setState(() => showList = v),
            ),
            if (result != null) _ResultCard(result: result!, line: log!),
            const Divider(height: 1),
            Expanded(
              child: showList
                  ? ListView(
                      children: [
                        for (final s in kSymbols) _AssetRow(symbol: s, quote: market.quotes[s]!),
                      ],
                    )
                  : const Center(child: Text('Lista oculta durante la prueba')),
            ),
          ],
        ),
      ),
    );
  }
}

class _AssetRow extends StatelessWidget {
  final String symbol;
  final ValueNotifier<Quote> quote;
  const _AssetRow({required this.symbol, required this.quote});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Quote>(
      valueListenable: quote,
      builder: (context, q, _) {
        final up = q.changePct >= 0;
        final color = up ? Colors.greenAccent : Colors.redAccent;
        return ListTile(
          leading: CircleAvatar(child: Text(symbol.substring(0, 1))),
          title: Text(symbol),
          subtitle: Text('${up ? '+' : ''}${q.changePct.toStringAsFixed(2)}%',
              style: TextStyle(color: color)),
          trailing: Text(
            '\$${q.price.toStringAsFixed(q.price < 10 ? 4 : 2)}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
        );
      },
    );
  }
}

class _ResultCard extends StatelessWidget {
  final Result result;
  final String line;
  const _ResultCard({required this.result, required this.line});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('FPS promedio: ${result.avgFps.toStringAsFixed(1)}'),
            Text('FPS mínimo: ${result.minFps.toStringAsFixed(1)}'),
            Text('Jank: ${result.jankPct.toStringAsFixed(1)} %'),
            Text('Eventos/s: ${result.eventsPerSec.toStringAsFixed(0)}'),
            Text('Cuadros medidos: ${result.frames}'),
          ],
        ),
      ),
    );
  }
}
