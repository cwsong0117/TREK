import 'package:Trek/utils/itinerary_geography_checker.dart';
import 'package:Trek/utils/transit_schedule_helper.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> place(
  int day,
  String start,
  String end,
  String name,
  String state, {
  String category = 'Attraction',
}) => {
  'dayNumber': day,
  'startTime': start,
  'endTime': end,
  'destination': name,
  'activityCategory': category,
  'state': state,
};

Map<String, dynamic> move(int day, String start, String end, String name) => {
  'dayNumber': day,
  'startTime': start,
  'endTime': end,
  'destination': name,
  'description': 'Commute',
  'activityCategory': 'Transportation',
};

List<String> check(
  List<Map<String, dynamic>> plan, [
  String destination = 'Kuala Lumpur, Sabah',
]) => ItineraryGeographyChecker.findIssues(plan, destination);

void main() {
  test('a normal one-state day passes', () {
    expect(
      check([
        place(1, '09:00', '10:30', 'Petronas Twin Towers', 'Kuala Lumpur'),
        move(1, '10:30', '10:45', 'Walk to KLCC Park'),
        place(1, '10:45', '12:00', 'KLCC Park', 'Kuala Lumpur'),
        move(1, '12:00', '12:30', 'Grab to Bukit Bintang'),
        place(1, '12:30', '13:30', 'Jalan Alor', 'Kuala Lumpur', category: 'Restaurant'),
      ], 'Kuala Lumpur'),
      isEmpty,
    );
  });

  test('KL in the morning, Sabah in the afternoon by Grab is rejected', () {
    final issues = check([
      place(2, '09:00', '12:00', 'Batu Caves', 'Selangor'),
      move(2, '12:00', '12:30', 'Grab to the next stop'),
      place(2, '12:30', '15:00', 'Kota Kinabalu City Mosque', 'Sabah'),
    ]);
    expect(issues.single, contains('without a flight'));
  });

  test('a flight that is far too short is rejected', () {
    final issues = check([
      place(2, '09:00', '12:00', 'Petronas Twin Towers', 'Kuala Lumpur'),
      move(2, '12:00', '12:45', 'AirAsia flight KUL to BKI'),
      place(2, '12:45', '15:00', 'Kota Kinabalu City Mosque', 'Sabah'),
    ]);
    expect(issues.single, contains('by flight, but it takes about'));
  });

  test('a realistic flight passes', () {
    expect(
      check([
        place(2, '08:00', '10:00', 'Petronas Twin Towers', 'Kuala Lumpur'),
        move(2, '10:00', '11:00', 'Grab to KLIA'),
        move(2, '11:00', '13:45', 'Flight to Kota Kinabalu'),
        place(2, '14:30', '17:00', 'Kota Kinabalu City Mosque', 'Sabah'),
      ]),
      isEmpty,
    );
  });

  test('a bus cannot cross to Sabah or Sarawak', () {
    final issues = check([
      place(1, '09:00', '11:00', 'Petronas Twin Towers', 'Kuala Lumpur'),
      move(1, '11:00', '19:00', 'Express bus to Kuching'),
      place(1, '19:00', '20:00', 'Kuching Waterfront', 'Sarawak'),
    ], 'Kuala Lumpur, Sarawak');
    expect(issues.single, contains('only connected by air'));
  });

  test('a train between Peninsular states needs realistic time', () {
    expect(
      check([
        place(1, '07:30', '08:30', 'Nasi lemak breakfast', 'Kuala Lumpur', category: 'Restaurant'),
        move(1, '08:30', '13:00', 'ETS train to Butterworth'),
        place(1, '13:30', '15:00', 'Penang Hill', 'Penang'),
      ], 'Kuala Lumpur, Penang'),
      isEmpty,
    );

    final tooFast = check([
      place(1, '07:30', '08:30', 'Nasi lemak breakfast', 'Kuala Lumpur', category: 'Restaurant'),
      move(1, '08:30', '09:30', 'ETS train to Butterworth'),
      place(1, '09:30', '11:00', 'Penang Hill', 'Penang'),
    ], 'Kuala Lumpur, Penang');
    expect(tooFast.single, contains('by train, but it takes about'));
  });

  test('local transport between two states is rejected ("streets" is not the ETS train)', () {
    final issues = check([
      place(1, '09:00', '11:00', 'Petronas Twin Towers', 'Kuala Lumpur'),
      move(1, '11:00', '11:30', 'Grab past the streets and markets'),
      place(1, '11:30', '13:00', 'Penang Hill', 'Penang'),
    ], 'Kuala Lumpur, Penang');
    expect(issues.single, contains('with no flight, train or bus'));
  });

  test('places outside the chosen destinations are reported', () {
    final issues = check([
      place(1, '09:00', '11:00', 'Petronas Twin Towers', 'Kuala Lumpur'),
      move(1, '11:00', '12:30', 'Express bus to Genting'),
      place(1, '13:00', '16:00', 'Genting Highlands', 'Pahang'),
    ], 'Kuala Lumpur');
    expect(issues, contains(contains('not one of the chosen destinations')));
  });

  test('Selangor counts as part of a Kuala Lumpur trip', () {
    expect(
      check([
        place(1, '09:00', '11:00', 'Batu Caves', 'Selangor'),
        move(1, '11:00', '11:40', 'Grab to Bukit Bintang'),
        place(1, '11:40', '13:00', 'Pavilion Kuala Lumpur', 'Kuala Lumpur'),
      ], 'Kuala Lumpur'),
      isEmpty,
    );
  });

  test('missing or unknown states are skipped, not rejected', () {
    expect(
      check([
        place(1, '09:00', '11:00', 'Petronas Twin Towers', 'Kuala Lumpur'),
        {
          'dayNumber': 1,
          'startTime': '11:30',
          'endTime': '12:30',
          'destination': 'Mystery Cafe',
          'activityCategory': 'Restaurant',
        },
        place(1, '13:00', '14:00', 'Somewhere', 'Atlantis'),
      ], 'Kuala Lumpur'),
      isEmpty,
    );
  });

  test('an overnight move to Sabah still needs a flight', () {
    final withoutFlight = check([
      place(1, '18:00', '20:00', 'Jalan Alor', 'Kuala Lumpur', category: 'Restaurant'),
      place(2, '09:00', '11:00', 'Kota Kinabalu City Mosque', 'Sabah'),
    ]);
    expect(withoutFlight.single, startsWith('Day 1 to Day 2:'));

    final withFlight = check([
      place(1, '18:00', '20:00', 'Jalan Alor', 'Kuala Lumpur', category: 'Restaurant'),
      move(2, '06:00', '08:45', 'Flight KUL to BKI'),
      place(2, '09:30', '11:00', 'Kota Kinabalu City Mosque', 'Sabah'),
    ]);
    expect(withFlight, isEmpty);
  });

  test('activities are checked in time order even if Gemini shuffles them', () {
    expect(
      check([
        place(1, '14:00', '16:00', 'Kota Kinabalu City Mosque', 'Sabah'),
        move(1, '10:00', '13:30', 'Flight to Kota Kinabalu'),
        place(1, '08:00', '10:00', 'Petronas Twin Towers', 'Kuala Lumpur'),
      ]),
      isEmpty,
    );
  });

  test('"Pulau Pinang" is recognised as Penang', () {
    expect(TransitScheduleHelper.travelArea('Pulau Pinang'), 'Penang');
  });
}
