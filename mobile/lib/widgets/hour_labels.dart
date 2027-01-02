import 'package:flutter/material.dart';

/// The hours named below a chart of a day, each where it is from 0 to 1; the ends stay inside. The
/// label of the chart says the same for VoiceOver.
class HourLabels extends StatelessWidget {
  const HourLabels(this.labels, {super.key});

  final List<(double, String)> labels;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Builder(
        builder: (context) => SizedBox(
          height: MediaQuery.textScalerOf(context).scale(16),
          child: Stack(
            children: [
              for (final (place, label) in labels)
                Align(
                  alignment: Alignment(place * 2 - 1, 0),
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodySmall!
                        .copyWith(fontSize: 12, height: 16 / 12),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
