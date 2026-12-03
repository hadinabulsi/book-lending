import 'package:book_lending/state/store.dart';
import 'package:material_ui/material_ui.dart';

/// Any letter in any script, used to tell LTR text from RTL. Compiled once.
final _letter = RegExp(r'\p{L}', unicode: true);

/// True when the first strongly directional letter of [s] is Arabic/Hebrew.
bool startsRtl(String s) {
  for (final r in s.runes) {
    if ((r >= 0x0590 && r <= 0x08FF) ||
        (r >= 0xFB1D && r <= 0xFDFF) ||
        (r >= 0xFE70 && r <= 0xFEFF)) {
      return true;
    }
    // Any other letter (Latin, Cyrillic, Greek, CJK…) is left-to-right.
    if (_letter.hasMatch(String.fromCharCode(r))) {
      return false;
    }
  }
  return store.ar;
}

/// Set [paragraph] for long text (descriptions): it then starts on the edge of its own language.
/// Text for data that comes from outside the UI language (book titles, authors,
/// categories). The paragraph direction follows the text itself, so an English title
/// keeps its punctuation and word order inside the Arabic UI, while `start` and `end`
/// alignment still follow the UI direction so the edges line up with the rest of the screen.
Widget dataText(
  String data, {
  TextStyle? style,
  int? maxLines,
  TextOverflow? overflow,
  TextAlign textAlign = TextAlign.start,
  bool paragraph = false,
}) {
  final uiRtl = store.ar;
  // Paragraphs read naturally: aligned to the text's own start edge.
  final align = paragraph
      ? TextAlign.start
      : switch (textAlign) {
          TextAlign.start => uiRtl ? TextAlign.right : TextAlign.left,
          TextAlign.end => uiRtl ? TextAlign.left : TextAlign.right,
          final other => other,
        };
  return Text(
    data,
    style: style,
    maxLines: maxLines,
    overflow: overflow,
    textAlign: align,
    textDirection: startsRtl(data) ? TextDirection.rtl : TextDirection.ltr,
  );
}
