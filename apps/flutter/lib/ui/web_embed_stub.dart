import 'package:flutter/widgets.dart';

/// Non-web platforms never use this (Android uses the native ad-block WebView).
Widget buildWebEmbed(String url) => const SizedBox.shrink();

Widget buildWebVideo(String url) => const SizedBox.shrink();
