import 'transit_schedule_helper.dart';

/// Finds impossible geography in a Gemini itinerary before it is accepted: a
/// place outside the chosen destinations, or a jump to another state with no
/// flight, train or bus (or too little time for it) - e.g. lunch in Kuala
/// Lumpur and an afternoon in Sabah.
///
/// Works on the raw activity maps Gemini returns ("dayNumber", "startTime",
/// "endTime", "activityCategory", "destination", "description", "state").
/// Activities with a missing or unknown "state" are skipped, so the check never
/// rejects what it cannot judge.
class ItineraryGeographyChecker {
  ItineraryGeographyChecker._();

  // Word boundaries matter: "ets" (the ETS train) must not match "streets".
  static final _flight = RegExp(
    r'\b(flight|fly|flying|plane|airasia|airlines?|firefly|maswings|batik air)\b',
    caseSensitive: false,
  );
  static final _train = RegExp(
    r'\b(train|ets|ktm|ktmb|komuter|rail|railway)\b',
    caseSensitive: false,
  );
  static final _bus = RegExp(r'\b(bus|coach)\b', caseSensitive: false);
  static final _ferry = RegExp(r'\b(ferry|boat)\b', caseSensitive: false);

  static const _borneo = {'Sabah', 'Sarawak'};

  /// One plain-English problem per issue; empty when the plan is fine.
  /// [destination] is the comma-separated list of states the user picked.
  static List<String> findIssues(List<dynamic> activities, String destination) {
    final chosen = destination
        .split(',')
        .map(TransitScheduleHelper.travelArea)
        .where((area) => area.isNotEmpty)
        .toSet();
    final items = activities.whereType<Map>().toList()
      ..sort((a, b) => _start(a).compareTo(_start(b)));

    final issues = <String>[];
    Map? previous; // last non-transport activity whose state is known
    var previousArea = '';
    final modes = <String>{}; // intercity modes seen since [previous]

    for (final item in items) {
      if ('${item['activityCategory']}'.toLowerCase() == 'transportation') {
        final mode = _mode('${item['destination'] ?? ''} ${item['description'] ?? ''}');
        if (mode != null) modes.add(mode);
        continue;
      }

      final area = TransitScheduleHelper.travelArea('${item['state'] ?? ''}');
      if (area.isEmpty) continue;

      final day = _day(item);
      final name = item['destination'] ?? 'an activity';
      if (chosen.isNotEmpty && !chosen.contains(area)) {
        issues.add(
          'Day $day: "$name" is in $area, which is not one of the chosen '
          'destinations ($destination).',
        );
      }

      if (previous != null && area != previousArea) {
        final previousDay = _day(previous);
        final when =
            previousDay == day ? 'Day $day' : 'Day $previousDay to Day $day';
        final crossesSea =
            _borneo.contains(previousArea) != _borneo.contains(area);
        final mode = ['flight', 'train', 'bus', 'ferry']
            .where(modes.contains)
            .firstOrNull;

        if (crossesSea && mode != 'flight') {
          issues.add(
            '$when: moves from $previousArea to $area without a flight; '
            'Peninsular Malaysia and Sabah/Sarawak are only connected by air.',
          );
        } else if (mode == null) {
          issues.add(
            '$when: moves from $previousArea ("${previous['destination']}") to '
            '$area ("$name") with no flight, train or bus in between.',
          );
        } else if (mode != 'ferry') {
          final needed = TransitScheduleHelper.getEstimatedDurationMinutes(
            transitType: mode,
            fromLocation: previousArea,
            toLocation: area,
          );
          final gap = _start(item) - _end(previous);
          // 30% slack: the durations are estimates, so flag only clear
          // impossibilities.
          if (gap < needed * 0.7) {
            issues.add(
              '$when: leaves ${TransitScheduleHelper.formatDuration(gap)} to '
              'travel from $previousArea to $area by $mode, but it takes about '
              '${TransitScheduleHelper.formatDuration(needed)}.',
            );
          }
        }
      }

      previous = item;
      previousArea = area;
      modes.clear();
    }
    return issues;
  }

  static String? _mode(String text) {
    if (_flight.hasMatch(text)) return 'flight';
    if (_train.hasMatch(text)) return 'train';
    if (_bus.hasMatch(text)) return 'bus';
    if (_ferry.hasMatch(text)) return 'ferry';
    return null;
  }

  static int _day(Map item) => int.tryParse('${item['dayNumber']}') ?? 1;

  /// Minutes from the start of Day 1.
  static int _start(Map item) =>
      (_day(item) - 1) * 1440 +
      TransitScheduleHelper.parseTimeToMinutes('${item['startTime'] ?? ''}');

  static int _end(Map item) {
    final start = _start(item);
    final raw = '${item['endTime'] ?? ''}'.trim();
    if (raw.isEmpty) return start;
    var end = (_day(item) - 1) * 1440 + TransitScheduleHelper.parseTimeToMinutes(raw);
    if (end < start) end += 1440; // ends after midnight
    return end;
  }
}
