import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/sport_names.dart';
import 'package:runningmate_companion/texts.dart';
import 'package:runningmate_companion/theme/colors.dart';
import 'package:runningmate_companion/theme/theme.dart';
import 'package:runningmate_companion/widgets/app_card.dart';
import 'package:runningmate_companion/widgets/app_tab_bar.dart';
import 'package:runningmate_companion/widgets/line_icon.dart';
import 'package:runningmate_companion/widgets/segmented_switch.dart';
import 'package:runningmate_companion/widgets/sport_icon.dart';
import 'package:runningmate_companion/widgets/value_tile.dart';

void main() {
  Future<void> show(
    WidgetTester tester,
    Brightness brightness,
    Widget child, {
    double textScale = 1,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: appTheme(brightness),
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(body: Center(child: child)),
      ),
    ),
  );

  /// The style the text is painted with.
  TextStyle styleOf(WidgetTester tester, String text) => tester
      .widget<RichText>(
        find.descendant(of: find.text(text), matching: find.byType(RichText)),
      )
      .text
      .style!;

  Material materialOf(WidgetTester tester, Type widget) => tester.widget(
    find
        .descendant(of: find.byType(widget), matching: find.byType(Material))
        .first,
  );

  /// The box painted directly around the icon.
  BoxDecoration boxAround(WidgetTester tester, Finder icon) =>
      tester
              .widget<Container>(
                find.ancestor(of: icon, matching: find.byType(Container)).first,
              )
              .decoration!
          as BoxDecoration;

  Color colorOf(WidgetTester tester, Finder lineIcon) =>
      tester.widget<LineIcon>(lineIcon).color;

  void expectTappable(Size size) {
    expect(size.width, greaterThanOrEqualTo(44));
    expect(size.height, greaterThanOrEqualTo(44));
  }

  for (final (brightness, colors) in [
    (Brightness.light, AppColors.light),
    (Brightness.dark, AppColors.dark),
  ]) {
    group('${brightness.name} mode:', () {
      testWidgets('a card has the shape and colours of the design', (
        tester,
      ) async {
        await show(tester, brightness, const AppCard(child: Text('In it')));
        final material = materialOf(tester, AppCard);
        expect(material.color, colors.card);
        expect(material.elevation, 0);
        expect(
          material.shape,
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: colors.border),
          ),
        );
        // No margin of its own, and 14 around the content.
        final card = tester.getRect(find.byType(AppCard));
        final content = tester.getRect(find.text('In it'));
        expect(content.left - card.left, 14);
        expect(card.width, content.width + 28);
        expect(find.byType(InkWell), findsNothing);
      });

      testWidgets('a card can be tapped and is then large enough', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        var taps = 0;
        await show(
          tester,
          brightness,
          AppCard(
            onTap: () => taps++,
            padding: EdgeInsets.zero,
            child: const SizedBox.square(dimension: 10),
          ),
        );
        expectTappable(tester.getSize(find.byType(InkWell)));
        expect(
          tester.getSemantics(find.byType(InkWell)),
          isSemantics(isButton: true, hasTapAction: true),
        );
        await tester.tap(find.byType(AppCard));
        expect(taps, 1);
        semantics.dispose();
      });

      testWidgets('a switch marks and changes the selected segment', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        var selected = 'month';
        await show(
          tester,
          brightness,
          StatefulBuilder(
            builder: (context, setState) => SegmentedSwitch(
              segments: const [
                ('day', 'Day'),
                ('week', 'Week'),
                ('month', 'Month'),
              ],
              selected: selected,
              onChanged: (value) => setState(() => selected = value),
            ),
          ),
        );

        Material segment(String label) => tester.widget(
          find
              .ancestor(of: find.text(label), matching: find.byType(Material))
              .first,
        );
        void expectSelected(String label) {
          for (final other in ['Day', 'Week', 'Month']) {
            final on = other == label;
            expect(
              segment(other).color,
              on ? colors.primary : Colors.transparent,
            );
            expect(
              styleOf(tester, other).color,
              on ? colors.onPrimary : colors.textMutedOnSurface,
            );
            expect(
              styleOf(tester, other).fontWeight,
              on ? FontWeight.w600 : FontWeight.w500,
            );
            expect(
              tester.getSemantics(find.text(other)),
              isSemantics(label: other, isButton: true, isSelected: on),
            );
            final size = tester.getSize(
              find.ancestor(
                of: find.text(other),
                matching: find.byType(InkWell),
              ),
            );
            expectTappable(size);
            // Not stretched to the height there is.
            expect(size.height, 44);
          }
        }

        expectSelected('Month');
        await tester.tap(find.text('Day'));
        await tester.pumpAndSettle();
        expect(selected, 'day');
        expectSelected('Day');

        // As high as its segments, too.
        expect(tester.getSize(find.byType(SegmentedSwitch<String>)).height, 52);
        final box =
            tester
                    .widget<Container>(
                      find
                          .descendant(
                            of: find.byType(SegmentedSwitch<String>),
                            matching: find.byType(Container),
                          )
                          .first,
                    )
                    .decoration!
                as BoxDecoration;
        expect(box.color, colors.surface);
        expect(box.borderRadius, BorderRadius.circular(16));
        expect(segment('Day').borderRadius, BorderRadius.circular(12));
        semantics.dispose();
      });

      testWidgets('a quiet switch wraps and marks without the main colour', (
        tester,
      ) async {
        var selected = 1;
        await show(
          tester,
          brightness,
          StatefulBuilder(
            builder: (context, setState) => SegmentedSwitch(
              segments: const [(1, 'One'), (2, 'Two'), (3, 'Three')],
              selected: selected,
              onChanged: (value) => setState(() => selected = value),
              columns: 2,
              quiet: true,
            ),
          ),
        );
        Rect rect(String label) => tester.getRect(
          find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
        );
        expect(rect('Two').top, rect('One').top);
        expect(rect('Three').top, rect('One').bottom + 4);
        expect(rect('Three').size, rect('One').size);
        await tester.tap(find.text('Three'));
        await tester.pumpAndSettle();
        expect(selected, 3);
        for (final (label, fill, text) in [
          ('Three', colors.selectedOnSurface, colors.text),
          ('One', Colors.transparent, colors.textMutedOnSurface),
        ]) {
          final material = tester.widget<Material>(
            find
                .ancestor(of: find.text(label), matching: find.byType(Material))
                .first,
          );
          expect(material.color, fill);
          expect(styleOf(tester, label).color, text);
          expect(styleOf(tester, label).fontWeight, FontWeight.w500);
        }
      });

      testWidgets('a sport icon is larger next to a title', (tester) async {
        await show(tester, brightness, const SportIcon('running', large: true));
        expect(tester.getSize(find.byType(SportIcon)), const Size.square(48));
        expect(tester.getSize(find.byType(LineIcon)), const Size.square(27));
      });

      testWidgets('a switch keeps long labels inside their segment', (
        tester,
      ) async {
        await show(
          tester,
          brightness,
          SizedBox(
            width: 300,
            child: SegmentedSwitch(
              segments: const [(1, 'Elevation'), (2, 'Pace'), (3, 'Pulse')],
              selected: 1,
              onChanged: (_) {},
            ),
          ),
          textScale: 3,
        );
        final segment = tester.getRect(
          find.ancestor(
            of: find.text('Elevation'),
            matching: find.byType(InkWell),
          ),
        );
        final label = tester.getRect(find.text('Elevation'));
        expect(label.left, greaterThanOrEqualTo(segment.left));
        expect(label.right, lessThanOrEqualTo(segment.right));
      });

      testWidgets('a value tile shows label, value and unit', (tester) async {
        final semantics = tester.ensureSemantics();
        await show(
          tester,
          brightness,
          const ValueTile(label: 'Pace', value: '5:30', unit: '/km'),
        );
        expect(materialOf(tester, ValueTile).color, colors.card);
        expect(styleOf(tester, 'Pace').color, colors.textMuted);
        expect(styleOf(tester, 'Pace').fontSize, 13);
        final value = styleOf(tester, '5:30 /km');
        expect(value.color, colors.text);
        expect(value.fontSize, 21);
        expect(tester.getSize(find.byType(ValueTile)).height, 78);
        // Read as one.
        expect(
          tester.getSemantics(find.text('Pace')),
          isSemantics(label: 'Pace\n5:30 /km'),
        );
        semantics.dispose();
      });

      testWidgets('a large value tile can be highlighted', (tester) async {
        await show(
          tester,
          brightness,
          const ValueTile(
            label: 'Distance',
            value: '8.42',
            unit: 'km',
            large: true,
            highlighted: true,
          ),
        );
        final material = materialOf(tester, ValueTile);
        expect(material.color, colors.primary);
        expect(
          material.shape,
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: colors.primary),
          ),
        );
        expect(styleOf(tester, 'Distance').color, colors.onPrimary);
        expect(styleOf(tester, '8.42 km').color, colors.onPrimary);
        expect(styleOf(tester, '8.42 km').fontSize, 32);
        expect(tester.getSize(find.byType(ValueTile)).height, 104);
      });

      testWidgets('a long value gets smaller in a narrow tile', (tester) async {
        await show(
          tester,
          brightness,
          const SizedBox(
            width: 100,
            child: ValueTile(label: 'Duration', value: '10:46:18', large: true),
          ),
          textScale: 2,
        );
        final tile = tester.getRect(find.byType(ValueTile));
        final value = tester.getRect(find.text('10:46:18'));
        expect(value.left, greaterThanOrEqualTo(tile.left));
        expect(value.right, lessThanOrEqualTo(tile.right));
      });

      testWidgets('the tab bar keeps clear of the home indicator', (
        tester,
      ) async {
        Future<double> below(double inset) async {
          await tester.pumpWidget(
            MaterialApp(
              theme: appTheme(brightness),
              home: MediaQuery(
                data: MediaQueryData(padding: EdgeInsets.only(bottom: inset)),
                child: Scaffold(
                  body: Center(
                    child: AppTabBar(
                      tabs: const [(LineIcons.activity, 'Activities')],
                      selected: 0,
                      onSelected: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          );
          return tester.getRect(find.byType(AppTabBar)).bottom -
              tester.getRect(find.byType(InkWell)).bottom;
        }

        expect(await below(0), 8);
        expect(await below(34), 34);
      });

      testWidgets('a line icon is drawn in its colour', (tester) async {
        final semantics = tester.ensureSemantics();
        await show(
          tester,
          brightness,
          LineIcon(LineIcons.bike, color: colors.cycling, size: 21),
        );
        final picture = tester.widget<SvgPicture>(find.byType(SvgPicture));
        expect(
          picture.colorFilter,
          ColorFilter.mode(colors.cycling, BlendMode.srcIn),
        );
        expect(tester.getSize(find.byType(SvgPicture)), const Size.square(21));
        // Not announced as an image.
        expect(find.semantics.byFlag(SemanticsFlag.isImage), findsNothing);
        semantics.dispose();
      });

      testWidgets('running, walking and cycling have their own icon', (
        tester,
      ) async {
        for (final (sports, icon, color, tile) in [
          (
            ['running', 'running_treadmill'],
            LineIcons.running,
            colors.running,
            colors.runningTile,
          ),
          (
            ['walking', 'walking_treadmill', 'hiking'],
            LineIcons.walking,
            colors.walking,
            colors.walkingTile,
          ),
          (
            ['biking', 'biking_stationary'],
            LineIcons.bike,
            colors.cycling,
            colors.cyclingTile,
          ),
        ]) {
          for (final sport in sports) {
            expect(sportNames, contains(sport));
            await show(tester, brightness, SportIcon(sport));
            await tester.pumpAndSettle();
            final shown = find.byType(LineIcon);
            expect(tester.widget<LineIcon>(shown).icon, icon, reason: sport);
            expect(colorOf(tester, shown), color, reason: sport);
            final box = boxAround(tester, shown);
            expect(box.color, tile, reason: sport);
            expect(box.borderRadius, BorderRadius.circular(12));
            expect(
              tester.getSize(find.byType(SportIcon)),
              const Size.square(42),
            );
          }
        }
      });

      testWidgets('every other sport shares a neutral icon', (tester) async {
        const own = {
          'running',
          'running_treadmill',
          'walking',
          'walking_treadmill',
          'hiking',
          'biking',
          'biking_stationary',
        };
        final others = [
          for (final sport in sportNames.keys)
            if (!own.contains(sport)) sport,
        ];
        await show(
          tester,
          brightness,
          SingleChildScrollView(
            child: Wrap(
              children: [for (final sport in others) SportIcon(sport)],
            ),
          ),
        );
        final icons = tester.widgetList<LineIcon>(
          find.byType(LineIcon, skipOffstage: false),
        );
        expect(icons, hasLength(others.length));
        expect(icons.map((icon) => icon.icon).toSet(), {LineIcons.activity});
        expect(icons.map((icon) => icon.color).toSet(), {
          colors.textMutedOnSurface,
        });
        expect(
          boxAround(tester, find.byType(LineIcon).first).color,
          colors.surface,
        );
      });

      testWidgets('the tab bar marks and changes the active tab', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        var selected = 0;
        await show(
          tester,
          brightness,
          StatefulBuilder(
            builder: (context, setState) => AppTabBar(
              tabs: const [
                (LineIcons.activity, 'Activities'),
                (LineIcons.heartPulse, 'Daily values'),
              ],
              selected: selected,
              onSelected: (tab) => setState(() => selected = tab),
            ),
          ),
        );
        final bar = materialOf(tester, AppTabBar);
        expect(bar.color, colors.tabBar);
        expect(bar.shape, Border(top: BorderSide(color: colors.tabBarBorder)));

        void expectActive(String label) {
          for (final (other, icon) in [
            ('Activities', LineIcons.activity),
            ('Daily values', LineIcons.heartPulse),
          ]) {
            final on = other == label;
            final shown = find.byWidgetPredicate(
              (widget) => widget is LineIcon && widget.icon == icon,
            );
            expect(
              colorOf(tester, shown),
              on ? colors.onActiveTab : colors.tabLabel,
            );
            final pill = boxAround(tester, shown);
            expect(pill.color, on ? colors.activeTab : null);
            expect(pill.borderRadius, BorderRadius.circular(12));
            expect(
              styleOf(tester, other).color,
              on ? colors.text : colors.tabLabel,
            );
            expect(
              tester.getSemantics(find.text(other)),
              isSemantics(
                label: '$other\nTab ${other == 'Activities' ? 1 : 2} of 2',
                isButton: true,
                isSelected: on,
              ),
            );
            expectTappable(
              tester.getSize(
                find.ancestor(
                  of: find.text(other),
                  matching: find.byType(InkWell),
                ),
              ),
            );
          }
        }

        expectActive('Activities');
        await tester.tap(find.text('Daily values'));
        await tester.pumpAndSettle();
        expect(selected, 1);
        expectActive('Daily values');
        semantics.dispose();
      });

      testWidgets('tab labels grow only a little with the text size', (
        tester,
      ) async {
        Future<double> heightAt(double scale) async {
          await show(
            tester,
            brightness,
            AppTabBar(
              tabs: const [(LineIcons.activity, 'Activities')],
              selected: 0,
              onSelected: (_) {},
            ),
            textScale: scale,
          );
          return tester.getSize(find.text('Activities')).height;
        }

        final normal = await heightAt(1);
        expect(await heightAt(3), closeTo(normal * 1.3, 1));
      });
    });
  }

  test('names the switches in English and German', () {
    for (final (language, names) in [
      ('en', ['Day', 'Week', 'Month', 'Pace', 'Heart rate', 'Elevation']),
      ('de', ['Tag', 'Woche', 'Monat', 'Tempo', 'Puls', 'Höhe']),
    ]) {
      final texts = Texts(Locale(language));
      expect([
        texts.dayPeriod,
        texts.weekPeriod,
        texts.monthPeriod,
        texts.pace,
        texts.pulse,
        texts.elevation,
      ], names);
    }
  });
}
