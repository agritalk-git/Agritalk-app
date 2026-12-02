import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

import 'package:chcg_iot_app/core/api_service.dart';

class GrapeDiseasePage extends StatefulWidget {
  const GrapeDiseasePage({super.key});

  @override
  State<GrapeDiseasePage> createState() => _GrapeDiseasePageState();
}

class _GrapeDiseasePageState extends State<GrapeDiseasePage> {
  final apiService = ApiService();

  // 兩個場域
  static const _groupA = _GroupOption(
    uuid: 'f42a1553-591f-4ad7-8167-ae1ed4e6b6cd',
    label: '彰化縣溪湖鎮葡萄',
  );
  static const _groupB = _GroupOption(
    uuid: '7e98412d-117e-4fff-86a3-d0bd506173fe',
    label: '彰化縣大村鄉葡萄',
  );

  // 歷史資料（畫圖）
  List<ChartData> thripsHistA = [];
  List<ChartData> thripsHistB = [];
  List<ChartData> rotHistA = [];
  List<ChartData> rotHistB = [];
  List<ChartData> powderyHistA = [];
  List<ChartData> powderyHistB = [];

  bool loading = true;
  String? loadError;

  @override
  void initState() {
    super.initState();
    _fetchAll();
  }

  /// 包一層：量測每支 API 的時間並回傳結果
  Future<T?> _timed<T>({
    required String label,
    required Future<T?> Function() run,
  }) async {
    final sw = Stopwatch()..start();
    try {
      final result = await run();
      sw.stop();
      print('[TIMING] $label -> ${sw.elapsedMilliseconds} ms');
      return result;
    } catch (e) {
      sw.stop();
      print('[TIMING][ERROR] $label -> ${sw.elapsedMilliseconds} ms, error: $e');
      rethrow;
    }
  }

  Future<void> _fetchAll() async {
    setState(() {
      loading = true;
      loadError = null;
    });

    try {
      // 兩個場域 × 三種病害 = 6 支歷史資料請求併發
      final futures = await Future.wait([
        _timed<List<dynamic>?>(
          label: '${_groupA.label} - 歷史 小黃薊馬',
          run: () => apiService.fetchGroupScoreHistory(
            groupUUID: _groupA.uuid, fruit: '葡萄', disease: '小黃薊馬',
          ),
        ),
        _timed<List<dynamic>?>(
          label: '${_groupA.label} - 歷史 晚腐病',
          run: () => apiService.fetchGroupScoreHistory(
            groupUUID: _groupA.uuid, fruit: '葡萄', disease: '晚腐病',
          ),
        ),
        _timed<List<dynamic>?>(
          label: '${_groupA.label} - 歷史 白粉病',
          run: () => apiService.fetchGroupScoreHistory(
            groupUUID: _groupA.uuid, fruit: '葡萄', disease: '白粉病',
          ),
        ),
        _timed<List<dynamic>?>(
          label: '${_groupB.label} - 歷史 小黃薊馬',
          run: () => apiService.fetchGroupScoreHistory(
            groupUUID: _groupB.uuid, fruit: '葡萄', disease: '小黃薊馬',
          ),
        ),
        _timed<List<dynamic>?>(
          label: '${_groupB.label} - 歷史 晚腐病',
          run: () => apiService.fetchGroupScoreHistory(
            groupUUID: _groupB.uuid, fruit: '葡萄', disease: '晚腐病',
          ),
        ),
        _timed<List<dynamic>?>(
          label: '${_groupB.label} - 歷史 白粉病',
          run: () => apiService.fetchGroupScoreHistory(
            groupUUID: _groupB.uuid, fruit: '葡萄', disease: '白粉病',
          ),
        ),
      ]);

      if (!mounted) return;

      final histThripsARaw = futures[0];
      final histRotARaw = futures[1];
      final histPowderyARaw = futures[2];
      final histThripsBRaw = futures[3];
      final histRotBRaw = futures[4];
      final histPowderyBRaw = futures[5];

      List<ChartData> toChart(List<dynamic>? raw) {
        if (raw == null) return [];
        return raw.map<ChartData>((e) {
          final t = DateTime.parse(e['time'].toString());
          final v = double.tryParse(e['score']?.toString() ?? '0') ?? 0.0;
          return ChartData(t, v);
        }).toList()
          ..sort((a, b) => a.time.compareTo(b.time));
      }

      setState(() {
        thripsHistA = toChart(histThripsARaw);
        thripsHistB = toChart(histThripsBRaw);
        rotHistA = toChart(histRotARaw);
        rotHistB = toChart(histRotBRaw);
        powderyHistA = toChart(histPowderyARaw);
        powderyHistB = toChart(histPowderyBRaw);
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = '資料載入失敗：$e';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(loadError!)),
      );
    }
  }

  Future<void> _onRefresh() async => _fetchAll();

  String getRiskLabel(double score) {
    if (score >= 60) return "高";
    if (score >= 30) return "中";
    return "低";
  }

  Color getRiskColor(double score) {
    if (score >= 60) return Colors.red;
    if (score >= 30) return Colors.orange;
    return Colors.green;
  }

  Widget _buildGroupScore(String label, double? score) {
    final scoreText =
        score == null
            ? '$label：無歷史分數'
            : '$label：${getRiskLabel(score)}（${score.toStringAsFixed(1)}%）';
    return Row(
      children: [
        const Icon(Icons.location_on, color: Colors.indigo),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            scoreText,
            style: TextStyle(
              fontSize: 14,
              color: score == null ? Colors.grey : getRiskColor(score),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCombinedCard({
    required String title,
    required List<ChartData> histA,
    required List<ChartData> histB,
    required String labelA,
    required String labelB,
  }) {
    final latestScoreA = histA.isEmpty ? null : histA.last.value;
    final latestScoreB = histB.isEmpty ? null : histB.last.value;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 標題
            Row(
              children: [
                const Icon(Icons.bug_report, color: Color(0xFF7B4DBB)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF7B4DBB),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildGroupScore(labelA, latestScoreA),
                const SizedBox(height: 8),
                _buildGroupScore(labelB, latestScoreB),
              ],
            ),
            const SizedBox(height: 12),
            // 圖表（兩條線疊在同一張）
            if (histA.isEmpty && histB.isEmpty)
              const Text('無歷史資料', style: TextStyle(color: Colors.grey))
            else
              SizedBox(
                height: 260,
                child: SfCartesianChart(
                  legend: const Legend(
                    isVisible: true,
                    position: LegendPosition.bottom,
                  ),
                  primaryXAxis: DateTimeAxis(
                    dateFormat: DateFormat('MM/dd'),
                    intervalType: DateTimeIntervalType.days,
                  ),
                  primaryYAxis: NumericAxis(
                    title: AxisTitle(text: '風險指數(%)'),
                    minimum: 0,
                    maximum: 100,
                  ),
                  tooltipBehavior: TooltipBehavior(
                    enable: true,
                    format: 'series.name\n{point.x} : {point.y}%',
                  ),
                  zoomPanBehavior: ZoomPanBehavior(
                    enablePinching: true,
                    enablePanning: true,
                    enableDoubleTapZooming: true,
                  ),
                  series: <CartesianSeries>[
                    LineSeries<ChartData, DateTime>(
                      name: labelA,
                      dataSource: histA,
                      xValueMapper: (ChartData d, _) => d.time,
                      yValueMapper: (ChartData d, _) => d.value,
                      // 不指定顏色：交由套件自動分色
                      markerSettings: const MarkerSettings(isVisible: true),
                    ),
                    LineSeries<ChartData, DateTime>(
                      name: labelB,
                      dataSource: histB,
                      xValueMapper: (ChartData d, _) => d.time,
                      yValueMapper: (ChartData d, _) => d.value,
                      markerSettings: const MarkerSettings(isVisible: true),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final labelA = _groupA.label;
    final labelB = _groupB.label;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF7B4DBB),
        elevation: 0,
        foregroundColor: Colors.white,
        centerTitle: true,
        title: const Text(
          '葡萄雲 - 病蟲害預測（雙鄉鎮同圖）',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 19),
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _onRefresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  if (loadError != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Text(loadError!, style: const TextStyle(color: Colors.red)),
                    ),

                  // 小黃薊馬：兩鄉鎮同一張圖
                  _buildCombinedCard(
                    title: '小黃薊馬',
                    histA: thripsHistA,
                    histB: thripsHistB,
                    labelA: labelA,
                    labelB: labelB,
                  ),

                  // 晚腐病：兩鄉鎮同一張圖
                  _buildCombinedCard(
                    title: '晚腐病',
                    histA: rotHistA,
                    histB: rotHistB,
                    labelA: labelA,
                    labelB: labelB,
                  ),

                  // 白粉病：兩鄉鎮同一張圖
                  _buildCombinedCard(
                    title: '白粉病',
                    histA: powderyHistA,
                    histB: powderyHistB,
                    labelA: labelA,
                    labelB: labelB,
                  ),

                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }
}

// ===== Models & Helpers =====

class ChartData {
  final DateTime time;
  final double value;
  ChartData(this.time, this.value);
}

class _GroupOption {
  final String uuid;
  final String label;
  const _GroupOption({required this.uuid, required this.label});
}
