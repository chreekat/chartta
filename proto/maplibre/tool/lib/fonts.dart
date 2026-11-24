import 'dart:convert';

/// Every font stack a style's `text-font` values can evaluate to, each as the
/// `{fontstack}` string of a glyph request.
Set<String> fontStacksInStyle(String styleJson) {
  final style = jsonDecode(styleJson) as Map<String, Object?>;
  final stacks = <String>{};
  for (final layer in (style['layers'] as List?) ?? const []) {
    final layout = (layer as Map)['layout'] as Map?;
    final font = layout?['text-font'];
    if (font != null) _collect(font, stacks);
  }
  return stacks;
}

/// A list of only strings is a font stack; any other list is an expression
/// whose arguments may hold stacks (as `["literal", [...]]` or bare).
void _collect(Object? value, Set<String> into) {
  if (value is! List) return;
  if (value.isNotEmpty && value.every((e) => e is String)) {
    // An expression with string-only arguments, like ["get", "name"] or
    // ["zoom"], is not a stack.
    if (!_operators.contains(value.first)) {
      into.add(value.cast<String>().join(','));
    }
    return;
  }
  for (final element in value) {
    _collect(element, into);
  }
}

const _operators = {
  'get',
  'literal',
  'match',
  'step',
  'case',
  'coalesce',
  'zoom',
  'has',
  'to-string',
  'concat',
  'interpolate',
  'linear',
  'exponential',
  'let',
  'var',
};
