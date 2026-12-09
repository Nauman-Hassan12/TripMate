import 'package:flutter/material.dart';

import '../models/trip.dart';
import 'landscape_scene.dart';

/// The picture for a trip: a painted landscape chosen by the trip, with a
/// dark fade at the bottom so white text on top of it stays readable.
class TripScene extends StatelessWidget {
  final Trip trip;
  final bool animate;

  const TripScene({super.key, required this.trip, this.animate = false});

  /// The same trip always gets the same scene.
  static int seedFor(Trip t) => stableSeed('${t.destination}#${t.id ?? 0}');

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      LandscapeScene(seed: seedFor(trip), animate: animate),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.45, 1],
            colors: [Colors.transparent, Color(0x99000000)],
          ),
        ),
      ),
    ],
  );
}

/// White text with a soft shadow, for writing on top of a scene.
const sceneTitleStyle = TextStyle(
  color: Colors.white,
  fontWeight: FontWeight.bold,
  shadows: [Shadow(blurRadius: 6, color: Colors.black54)],
);
