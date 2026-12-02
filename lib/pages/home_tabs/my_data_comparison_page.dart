import 'package:chcg_iot_app/core/api_service.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

class MyDataComparisonPage extends StatefulWidget {
  const MyDataComparisonPage({super.key});

  @override
  State<MyDataComparisonPage> createState() => _MyDataComparisonPageState();
}

class _MyDataComparisonPageState extends State<MyDataComparisonPage> {
  static const _primaryColor = Color(0xFF7B4DBB);
  static const _maxComparisonLines = 3;

  static const _groups = <_ComparisonGroup>[
    _ComparisonGroup('芭樂（溪州鄉）', '9d9c7009-0661-4618-9d13-592f589d49b1'),
    _ComparisonGroup('芭樂（社頭鄉）', '3f72eb66-32e2-4241-8a72-58c235ac6164'),
    _ComparisonGroup('葡萄（溪湖鎮）', 'f42a1553-591f-4ad7-8167-ae1ed4e6b6cd'),
    _ComparisonGroup('葡萄（大村鄉）', '7e98412d-117e-4fff-86a3-d0bd506173fe'),
    _ComparisonGroup('白柚', '7510d599-1f03-4a07-9cac-a1df02cad742'),
    _ComparisonGroup('小果番茄', 'b7895c70-c8e0-48c7-b9d0-2695f9385795'),
    _ComparisonGroup('芒果', '48780a4b-f138-4916-aa46-f19622c317e8'),
    _ComparisonGroup('洋香瓜', '50d44caf-c083-4f0f-b709-5208aa56ac6c'),
    _ComparisonGroup('紅龍果', 'f761b767-48f0-4911-956a-3801f00f89cc'),
    _ComparisonGroup('小黃瓜', '20721751-6c23-4e83-b556-88256921d015'),
    _ComparisonGroup('青蔥', 'd57e3d57-654a-4b0e-92a3-72b5e4a71da6'),
    _ComparisonGroup('豌豆', '6b15a113-3a8c-4f6a-8021-4f4c7e20906c'),
    _ComparisonGroup('花卉', 'a0c34dd5-1755-4cf4-a6fb-e71c65d2f167'),
  ];

  static const _featureNames = <String, String>{
    'Temperature': '環境溫度 (°C)',
    'Humidity': '環境相對濕度 (%)',
    'Luminance': '照度 (lux)',
    'Illuminance': '光照 (Lux)',
    'Photosynthetically Active Radiation': '光合有效輻射',
    'Solar Radiation': '紫外線 (UVI)',
    'Carbon Dioxide': '二氧化碳 (ppm)',
    'Atmospheric Pressure': '大氣壓力 (hPa)',
    'Precipitation': '時降雨量 (mm/h)',
    'Soil Temperature': '土壤溫度 (°C)',
    'Soil Moisture': '土壤濕度 (%)',
    'Soil Electrical Conductivity': '土壤電導度 (μS/cm)',
    'Potential of Hydrogen': '酸鹼度 (pH)',
    'SoilP': '土壤_磷 (mg/kg)',
    'SoilK': '土壤_鉀 (mg/kg)',
    'SoilN': '土壤_氮 (mg/kg)',
    'Wind Direction': '風向 (°)',
    'Wind Speed': '風速 (m/s)',
  };

  static const _comparisonColors = [Colors.blue, Colors.green, Colors.purple];

  final _apiService = ApiService();
  DateTime _startTime = DateTime.now().subtract(const Duration(days: 1));
  DateTime _endTime = DateTime.now();
  bool _loading = true;
  bool _isLoggedIn = false;
  String? _error;
  List<_SensorChannel> _sensors = const [];
  Set<String> _selectedGroupIds = {};
  Set<String> _selectedDeviceIds = {};
  Map<String, Map<String, List<_ObservationPoint>>> _series = {};
  Map<String, Map<String, Color>> _seriesColors = {};

  List<_SensorDevice> get _sensorDevices {
    final devicesById = <String, _SensorDevice>{};
    for (final sensor in _sensors) {
      devicesById
          .putIfAbsent(
            sensor.deviceUUID,
            () => _SensorDevice(
              deviceUUID: sensor.deviceUUID,
              name: sensor.deviceName,
            ),
          )
          .channels
          .add(sensor);
    }
    return devicesById.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  List<String> get _features {
    final features = <String>{..._featureNames.keys};
    features.addAll(_sensors.map((sensor) => sensor.featureEnglishName));
    return features.toList();
  }

  String _featureTitle(String feature) {
    final knownName = _knownFeatureName(feature);
    if (knownName != null) return knownName;
    for (final sensor in _sensors) {
      if (sensor.featureEnglishName == feature) return sensor.displayFeature;
    }
    return feature;
  }

  String? _knownFeatureName(String feature) {
    final normalizedFeature = feature.trim().toLowerCase();
    for (final entry in _featureNames.entries) {
      if (entry.key.toLowerCase() == normalizedFeature) return entry.value;
    }
    return null;
  }

  String _firstNonEmptyText(
    Iterable<dynamic> values, {
    required String fallback,
  }) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return fallback;
  }

  @override
  void initState() {
    super.initState();
    _loadSources();
  }

  Future<void> _loadSources({bool openSelector = true}) async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');
      final isLoggedIn =
          token != null && token.isNotEmpty && token != 'GUEST_MODE';
      final sensorsByKey = <String, _SensorChannel>{};

      if (isLoggedIn) {
        final targets = await _apiService.fetchTargets(token);
        if (targets == null) {
          throw Exception('無法取得帳號的田區清單');
        }

        final devicesByTarget = await Future.wait(
          targets.whereType<Map>().map((target) async {
            final targetUUID = (target['targetUUID'] ?? '').toString();
            if (targetUUID.isEmpty) return <dynamic>[];
            final devices = await _apiService.fetchDevices(token, targetUUID);
            if (devices == null) {
              throw Exception('無法取得田區裝置資料');
            }
            return devices;
          }),
        );

        for (final device in devicesByTarget.expand((devices) => devices)) {
          if (device is! Map) continue;
          final deviceUUID = (device['deviceUUID'] ?? '').toString();
          if (deviceUUID.isEmpty) continue;

          final deviceName = _firstNonEmptyText([
            device['name'],
            device['deviceName'],
          ], fallback: '未命名裝置');
          final observations = device['observationlatest'];
          if (observations is! List) continue;

          for (final observation in observations) {
            if (observation is! Map) continue;
            final feature =
                (observation['featureEnglishName'] ?? '').toString();
            final serialId = (observation['serialId'] ?? '').toString();
            final style = (observation['style'] ?? '').toString().toLowerCase();
            if (feature.isEmpty ||
                serialId.isEmpty ||
                feature.toLowerCase() == 'camera' ||
                style == 'actuator') {
              continue;
            }
            final displayFeature = _firstNonEmptyText([
              observation['alias'],
              observation['deviceFeatureName'],
              _knownFeatureName(feature),
              feature,
            ], fallback: feature);
            final sensor = _SensorChannel(
              deviceUUID: deviceUUID,
              deviceName: deviceName,
              featureEnglishName: feature,
              serialId: serialId,
              displayFeature: displayFeature,
            );
            sensorsByKey[sensor.key] = sensor;
          }
        }
      }

      final sensors = sensorsByKey.values.toList();
      sensors.sort((a, b) => a.label.compareTo(b.label));
      if (!mounted) return;
      setState(() {
        _isLoggedIn = isLoggedIn;
        _sensors = sensors;
        _loading = false;
      });
      if (openSelector && mounted) {
        await _selectSources();
      } else {
        await _fetchSelectedData();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '資料來源載入失敗：$error';
        _loading = false;
      });
    }
  }

  Future<void> _fetchSelectedData() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final selectedGroups =
          _groups
              .where((group) => _selectedGroupIds.contains(group.uuid))
              .toList();
      final selectedSensors =
          _sensors
              .where((sensor) => _selectedDeviceIds.contains(sensor.deviceUUID))
              .toList();
      final nextSeries = <String, Map<String, List<_ObservationPoint>>>{};
      final nextSeriesColors = <String, Map<String, Color>>{};
      final tasks = <Future<void>>[];
      final sourceColors = <String, Color>{};
      var sourceColorIndex = 0;
      for (final group in selectedGroups) {
        sourceColors['group:${group.uuid}'] =
            _comparisonColors[sourceColorIndex++ % _comparisonColors.length];
      }
      final selectedDeviceIds = <String>{};
      for (final sensor in selectedSensors) {
        selectedDeviceIds.add(sensor.deviceUUID);
      }
      for (final deviceUUID in selectedDeviceIds) {
        sourceColors['device:$deviceUUID'] =
            _comparisonColors[sourceColorIndex++ % _comparisonColors.length];
      }

      for (final feature in _features) {
        nextSeries[feature] = {};
        nextSeriesColors[feature] = {};
        for (final group in selectedGroups) {
          tasks.add(() async {
            final data = await _apiService.fetchGroupObservation(
              groupUUID: group.uuid,
              featureEnglishName: feature,
              startTime: _startTime,
              endTime: _endTime,
              aggregate: 'hours',
            );
            if (data == null) {
              throw Exception(
                '無法載入${group.label}的${_featureNames[feature] ?? feature}',
              );
            }
            nextSeries[feature]![group.label] = _parseObservations(data);
            nextSeriesColors[feature]![group.label] =
                sourceColors['group:${group.uuid}']!;
          }());
        }

        final sensorsByDevice = <String, _SensorChannel>{};
        for (final sensor in selectedSensors.where(
          (item) => item.featureEnglishName == feature,
        )) {
          final current = sensorsByDevice[sensor.deviceUUID];
          if (current == null ||
              (sensor.serialId == '2' && current.serialId != '2')) {
            sensorsByDevice[sensor.deviceUUID] = sensor;
          }
        }
        for (final sensor in sensorsByDevice.values.take(
          _maxComparisonLines - selectedGroups.length,
        )) {
          tasks.add(() async {
            final data = await _apiService.fetchObservationRawData(
              deviceUUID: sensor.deviceUUID,
              featureEnglishName: sensor.featureEnglishName,
              serialId: sensor.serialId,
              startTime: _startTime,
              endTime: _endTime,
              aggregate: 'hours',
            );
            if (data == null) {
              throw Exception('無法載入${sensor.label}的資料');
            }
            final seriesName = _sensorSeriesName(sensor);
            nextSeries[feature]![seriesName] = _parseObservations(data);
            nextSeriesColors[feature]![seriesName] =
                sourceColors['device:${sensor.deviceUUID}']!;
          }());
        }
      }

      await Future.wait(tasks);
      if (!mounted) return;
      setState(() {
        _series = nextSeries;
        _seriesColors = nextSeriesColors;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '觀測資料載入失敗：$error';
        _loading = false;
      });
    }
  }

  List<_ObservationPoint> _parseObservations(List<dynamic> data) {
    return data
        .whereType<Map>()
        .map((item) {
          final time = DateTime.tryParse(item['time']?.toString() ?? '');
          final value = double.tryParse(item['value']?.toString() ?? '');
          if (time == null || value == null) return null;
          return _ObservationPoint(time, value);
        })
        .whereType<_ObservationPoint>()
        .toList()
      ..sort((a, b) => a.time.compareTo(b.time));
  }

  Future<void> _selectDate({required bool isStart}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? _startTime : _endTime,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 3)),
    );
    if (picked == null || !mounted) return;

    setState(() {
      if (isStart) {
        _startTime = DateTime(picked.year, picked.month, picked.day);
        if (_endTime.isBefore(_startTime)) {
          _endTime = DateTime(
            picked.year,
            picked.month,
            picked.day,
            23,
            59,
            59,
          );
        }
      } else {
        _endTime = DateTime(picked.year, picked.month, picked.day, 23, 59, 59);
        if (_endTime.isBefore(_startTime)) {
          _startTime = DateTime(picked.year, picked.month, picked.day);
        }
      }
    });
    _fetchSelectedData();
  }

  Future<void> _selectSources() async {
    final selectedGroups = Set<String>.from(_selectedGroupIds);
    final selectedDevices = Set<String>.from(_selectedDeviceIds);
    final sensorDevices = _sensorDevices;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final currentSelectionCount =
                selectedGroups.length + selectedDevices.length;
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.sizeOf(context).height * 0.78,
                child: Column(
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 4, 20, 12),
                      child: Text(
                        '選擇比較資料（最多 $_maxComparisonLines 項）',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(bottom: 8),
                            child: Text(
                              '最多選擇 $_maxComparisonLines 個群組或裝置；每張圖最多顯示 $_maxComparisonLines 條數線。',
                              style: TextStyle(color: Colors.black54),
                            ),
                          ),
                          const _SourceSectionTitle('智慧雲平均數據'),
                          if (!_isLoggedIn)
                            const Padding(
                              padding: EdgeInsets.all(12),
                              child: Text('登入後可載入群組與裝置資料。'),
                            ),
                          ..._groups.map(
                            (group) => CheckboxListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(group.label),
                              value: selectedGroups.contains(group.uuid),
                              onChanged:
                                  !_isLoggedIn ||
                                          (!selectedGroups.contains(
                                                group.uuid,
                                              ) &&
                                              currentSelectionCount >=
                                                  _maxComparisonLines)
                                      ? null
                                      : (value) => setSheetState(() {
                                        if (value == true) {
                                          selectedGroups.add(group.uuid);
                                        } else {
                                          selectedGroups.remove(group.uuid);
                                        }
                                      }),
                            ),
                          ),
                          const Divider(),
                          const _SourceSectionTitle('我的裝置'),
                          if (_isLoggedIn && sensorDevices.isEmpty)
                            const Padding(
                              padding: EdgeInsets.all(12),
                              child: Text('目前沒有可選擇的裝置資料。'),
                            ),
                          ...sensorDevices.map(
                            (device) => CheckboxListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(device.name),
                              value: selectedDevices.contains(
                                device.deviceUUID,
                              ),
                              onChanged:
                                  !selectedDevices.contains(
                                            device.deviceUUID,
                                          ) &&
                                          currentSelectionCount >=
                                              _maxComparisonLines
                                      ? null
                                      : (value) => setSheetState(() {
                                        if (value == true) {
                                          selectedDevices.add(
                                            device.deviceUUID,
                                          );
                                        } else {
                                          selectedDevices.remove(
                                            device.deviceUUID,
                                          );
                                        }
                                      }),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('套用'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) return;
    setState(() {
      _selectedGroupIds = selectedGroups;
      _selectedDeviceIds = selectedDevices;
    });
    _fetchSelectedData();
  }

  @override
  Widget build(BuildContext context) {
    final featuresWithData =
        _features.where((feature) {
          final featureSeries = _series[feature];
          return featureSeries != null &&
              featureSeries.values.any((points) => points.isNotEmpty);
        }).toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: _primaryColor,
        foregroundColor: Colors.white,
        centerTitle: true,
        title: const Text(
          '數據比較',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 19),
        ),
        actions: [
          IconButton(
            tooltip: '重新載入',
            onPressed:
                _loading ? null : () => _loadSources(openSelector: false),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _dateButton(
                        label:
                            '開始：${DateFormat('yyyy-MM-dd').format(_startTime)}',
                        onPressed:
                            _loading ? null : () => _selectDate(isStart: true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _dateButton(
                        label:
                            '結束：${DateFormat('yyyy-MM-dd').format(_endTime)}',
                        onPressed:
                            _loading ? null : () => _selectDate(isStart: false),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _loading ? null : _selectSources,
                    icon: const Icon(Icons.tune),
                    label: Text('選擇比較資料（$_selectedSourceCount）'),
                  ),
                ),
              ],
            ),
          ),
          if (!_isLoggedIn)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Text(
                '登入後即可查看果樹群組及個別裝置資料。',
                style: TextStyle(color: Colors.black54),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _error!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
                  TextButton(onPressed: _loadSources, child: const Text('重試')),
                ],
              ),
            ),
          const Divider(height: 1),
          Expanded(
            child:
                _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _selectedSourceCount == 0
                    ? const Center(child: Text('請先選擇要比較的果樹群組或裝置。'))
                    : featuresWithData.isEmpty
                    ? const Center(child: Text('所選來源目前沒有觀測資料。'))
                    : ListView(
                      children: [
                        for (final feature in featuresWithData)
                          _FeatureChart(
                            title: _featureTitle(feature),
                            series: _series[feature] ?? const {},
                            seriesColors: _seriesColors[feature] ?? const {},
                          ),
                      ],
                    ),
          ),
        ],
      ),
    );
  }

  int get _selectedSourceCount =>
      _selectedGroupIds.length + _selectedDeviceIds.length;

  String _sensorSeriesName(_SensorChannel sensor) {
    final sameNameDevices = _sensorDevices.where(
      (device) => device.name == sensor.deviceName,
    );
    final deviceLabel =
        sameNameDevices.length > 1
            ? '${sensor.deviceName} (${sensor.deviceUUID.substring(0, 8)})'
            : sensor.deviceName;
    return deviceLabel;
  }

  Widget _dateButton({
    required String label,
    required VoidCallback? onPressed,
  }) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
    );
  }
}

class _ComparisonGroup {
  final String label;
  final String uuid;

  const _ComparisonGroup(this.label, this.uuid);
}

class _SensorChannel {
  final String deviceUUID;
  final String deviceName;
  final String featureEnglishName;
  final String serialId;
  final String displayFeature;

  const _SensorChannel({
    required this.deviceUUID,
    required this.deviceName,
    required this.featureEnglishName,
    required this.serialId,
    required this.displayFeature,
  });

  String get key => '$deviceUUID|$featureEnglishName|$serialId';
  String get label => '$deviceName · $displayFeature';
}

class _SensorDevice {
  final String deviceUUID;
  final String name;
  final List<_SensorChannel> channels = [];

  _SensorDevice({required this.deviceUUID, required this.name});
}

class _ObservationPoint {
  final DateTime time;
  final double value;

  const _ObservationPoint(this.time, this.value);
}

class _SourceSectionTitle extends StatelessWidget {
  final String title;

  const _SourceSectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
      ),
    );
  }
}

class _FeatureChart extends StatelessWidget {
  final String title;
  final Map<String, List<_ObservationPoint>> series;
  final Map<String, Color> seriesColors;

  const _FeatureChart({
    required this.title,
    required this.series,
    required this.seriesColors,
  });

  @override
  Widget build(BuildContext context) {
    final chartSeries = <CartesianSeries<_ObservationPoint, DateTime>>[];
    for (final entry in series.entries) {
      if (entry.value.isEmpty) continue;
      chartSeries.add(
        LineSeries<_ObservationPoint, DateTime>(
          dataSource: entry.value,
          xValueMapper: (point, _) => point.time,
          yValueMapper: (point, _) => point.value,
          name: entry.key,
          color: seriesColors[entry.key] ?? Colors.blue,
          width: 2,
          markerSettings: const MarkerSettings(isVisible: true),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Card(
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              if (chartSeries.isEmpty)
                const Text('查無資料', style: TextStyle(color: Colors.grey))
              else
                SizedBox(
                  height: 260,
                  child: SfCartesianChart(
                    tooltipBehavior: TooltipBehavior(enable: true),
                    primaryXAxis: DateTimeAxis(
                      dateFormat: DateFormat('MM/dd HH:mm'),
                      intervalType: DateTimeIntervalType.auto,
                    ),
                    primaryYAxis: NumericAxis(
                      majorGridLines: const MajorGridLines(width: 0.3),
                    ),
                    zoomPanBehavior: ZoomPanBehavior(
                      enablePinching: true,
                      enablePanning: true,
                      enableDoubleTapZooming: true,
                    ),
                    series: chartSeries,
                    legend: const Legend(
                      isVisible: true,
                      position: LegendPosition.bottom,
                      overflowMode: LegendItemOverflowMode.wrap,
                      toggleSeriesVisibility: true,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
