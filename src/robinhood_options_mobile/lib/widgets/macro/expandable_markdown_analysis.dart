import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:material_ui/material_ui.dart';

class ExpandableMarkdownAnalysis extends StatefulWidget {
  final String markdown;

  const ExpandableMarkdownAnalysis({super.key, required this.markdown});

  @override
  State<ExpandableMarkdownAnalysis> createState() =>
      _ExpandableMarkdownAnalysisState();
}

class _ExpandableMarkdownAnalysisState
    extends State<ExpandableMarkdownAnalysis> {
  static const double _collapsedMaxHeight = 140.0;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final bodyStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
          height: 1.48,
          color: colorScheme.onSurface.withValues(alpha: 0.82),
        );
    final shouldCollapse = widget.markdown.length > 320;

    final content = MarkdownBody(
      data: widget.markdown,
      styleSheet: MarkdownStyleSheet(
        p: bodyStyle,
        listBullet: Theme.of(context).textTheme.bodyMedium,
      ),
    );

    if (!shouldCollapse) return content;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_expanded)
          content
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: _collapsedMaxHeight),
            child: ClipRect(
              child: ShaderMask(
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.65, 1.0],
                  colors: [Colors.white, Colors.transparent],
                ).createShader(bounds),
                blendMode: BlendMode.dstIn,
                child: SingleChildScrollView(
                  physics: const NeverScrollableScrollPhysics(),
                  child: content,
                ),
              ),
            ),
          ),
        const SizedBox(height: 6),
        TextButton.icon(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            visualDensity: VisualDensity.compact,
          ),
          onPressed: () => setState(() => _expanded = !_expanded),
          icon: Icon(
            _expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
            size: 16,
          ),
          label: Text(_expanded ? 'Show less' : 'Read full analysis'),
        ),
      ],
    );
  }
}
