import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' as fmap;
import 'package:url_launcher/url_launcher.dart';

/// Tile source attribution layer built on [fmap.ExpandableAttributionLayer].
class MapAttributionLayer extends StatelessWidget {
  final String text;
  final Uri url;
  final Alignment alignment;

  const MapAttributionLayer({
    super.key,
    required this.text,
    required this.url,
    this.alignment = Alignment.bottomLeft,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: fmap.ExpandableAttributionLayer(
        alignment: alignment,
        expandedBuilder: (ctx) => Semantics(
          link: true,
          label: 'Map data attribution: $text',
          excludeSemantics: true,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () async {
                try {
                  await launchUrl(url, mode: LaunchMode.externalApplication);
                } catch (_) {}
              },
              child: Text(
                '\u00A9 $text',
                style: TextStyle(
                  decoration: TextDecoration.underline,
                  decorationColor: DefaultTextStyle.of(ctx).style.color,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
