import 'package:flutter/widgets.dart';

class TwinView extends StatelessWidget {
  const TwinView({super.key, required this.uri, required this.payload});

  final Uri uri;
  final String payload;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
