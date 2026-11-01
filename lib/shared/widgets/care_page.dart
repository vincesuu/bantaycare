import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import 'care_glass.dart';

class CarePage extends StatelessWidget {
  const CarePage({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return CareBackdrop(
      child: FocusTraversalGroup(
        policy: ReadingOrderTraversalPolicy(),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  MediaQuery.sizeOf(context).width >= 360
                      ? CareTokens.section
                      : CareTokens.inset,
                  20,
                  MediaQuery.sizeOf(context).width >= 360
                      ? CareTokens.section
                      : CareTokens.inset,
                  32,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
