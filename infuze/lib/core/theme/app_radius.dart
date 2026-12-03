import 'package:flutter/widgets.dart';

/// Corner radii from the designs.
abstract final class AppRadius {
  static const double sm = 8;

  /// Inputs, role cards, notes ("rounded-DEFAULT" = 1rem).
  static const double md = 16;

  /// Dashboard / data cards.
  static const double card = 20;
  static const double lg = 32;
  static const double xl = 48;

  /// Pills: buttons, chips, segmented controls.
  static const double pill = 999;

  static const smAll = BorderRadius.all(Radius.circular(sm));
  static const mdAll = BorderRadius.all(Radius.circular(md));
  static const cardAll = BorderRadius.all(Radius.circular(card));
  static const lgAll = BorderRadius.all(Radius.circular(lg));
  static const pillAll = BorderRadius.all(Radius.circular(pill));
}
