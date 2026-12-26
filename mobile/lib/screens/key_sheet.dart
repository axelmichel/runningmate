import 'package:flutter/material.dart';

import '../open_link.dart';
import '../providers.dart';
import '../providers/provider_controller.dart';
import '../providers/provider_service.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_sheet.dart';

/// What the user did in a [KeySheet]: entered a key, or removed it if that is null.
typedef KeyChange = ({ProviderKey? key});

/// Enters or removes the client ID and secret of the user's own app at a provider. The secret is
/// never shown again. Closing it changes nothing.
class KeySheet extends StatefulWidget {
  const KeySheet(this.provider, this.state, {super.key});

  final ActivityProvider provider;
  final ProviderState state;

  /// Returns the change to make, null if the sheet was closed.
  static Future<KeyChange?> open(
    BuildContext context,
    ActivityProvider provider,
    ProviderState state,
  ) => showAppSheet<KeyChange>(
    context,
    barrierLabel: Texts.of(context).closeUnchanged,
    builder: (_) => KeySheet(provider, state),
  );

  @override
  State<KeySheet> createState() => _KeySheetState();
}

class _KeySheetState extends State<KeySheet> {
  late final _id = TextEditingController(text: widget.state.keyId);
  final _secret = TextEditingController();

  /// What to say in red, if anything.
  String? _problem;

  @override
  void dispose() {
    _id.dispose();
    _secret.dispose();
    super.dispose();
  }

  void _close([KeyChange? change]) => Navigator.of(context).pop(change);

  void _done() {
    final key = (id: _id.text.trim(), secret: _secret.text.trim());
    if (key.id.isEmpty || key.secret.isEmpty) {
      return setState(() => _problem = Texts.of(context).enterBoth);
    }
    _close((key: key));
  }

  Future<void> _openPage(OwnApp app) async {
    final failed = Texts.of(context).pageNotOpened;
    setState(() => _problem = null);
    try {
      await LinkOpener.of(context)(Uri.parse(app.page));
    } on Exception {
      if (mounted) setState(() => _problem = failed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final name = widget.provider.name;
    final app = widget.provider.ownApp!;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final hint = theme.textTheme.bodySmall!.copyWith(
      fontSize: 14,
      height: 20 / 14,
    );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.page,
        20,
        AppSpacing.page,
        // The keyboard covers the home indicator.
        keyboard > 0
            ? keyboard + 16
            : MediaQuery.viewPaddingOf(context).bottom + 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    texts.ownAppAt(name),
                    style: theme.textTheme.titleMedium!.copyWith(
                      fontSize: 20,
                      height: 1.3,
                    ),
                  ),
                ),
              ),
              SheetCloseButton(
                tooltip: texts.closeUnchanged,
                onPressed: _close,
              ),
            ],
          ),
          Text(texts.ownAppHint(name, app.callbackDomain), style: hint),
          OutlinedButton(
            onPressed: () => _openPage(app),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 48),
              backgroundColor: colors.card,
              side: BorderSide(color: colors.border),
              textStyle: theme.textTheme.labelLarge!.copyWith(fontSize: 15),
            ),
            child: Text(texts.openPageOf(name), textAlign: TextAlign.center),
          ),
          _field(texts.clientId, _id, theme, colors),
          _field(texts.clientSecret, _secret, theme, colors, isSecret: true),
          if (_problem case final problem?)
            Semantics(
              liveRegion: true,
              child: Text(
                problem,
                style: hint.copyWith(color: theme.colorScheme.error),
              ),
            ),
          Text(texts.keyStaysHere, style: hint),
          FilledButton(
            onPressed: _done,
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            child: Text(texts.done),
          ),
          // The credentials of a connected one contain it.
          if (widget.state.keyId != null && !widget.state.isConnected)
            OutlinedButton(
              onPressed: () => _close((key: null)),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 48),
                foregroundColor: colors.text,
                side: BorderSide(color: colors.border),
              ),
              child: Text(texts.remove),
            ),
        ],
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController controller,
    ThemeData theme,
    AppColors colors, {
    bool isSecret = false,
  }) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.row),
      borderSide: BorderSide(color: color),
    );
    return TextField(
      controller: controller,
      obscureText: isSecret,
      autocorrect: false,
      enableSuggestions: false,
      onChanged: (_) => setState(() => _problem = null),
      textInputAction: isSecret ? TextInputAction.done : TextInputAction.next,
      onSubmitted: isSecret ? (_) => _done() : null,
      style: theme.textTheme.bodyMedium!.copyWith(color: colors.text),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: theme.textTheme.bodyMedium!.copyWith(
          color: colors.textMuted,
        ),
        filled: true,
        fillColor: colors.card,
        enabledBorder: border(colors.border),
        focusedBorder: border(colors.primary),
      ),
    );
  }
}
