import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import 'care_glass.dart';
import 'care_composition.dart';

class CarePage extends StatelessWidget {
  const CarePage({super.key, required this.children, this.sheet = false});

  final List<Widget> children;
  final bool sheet;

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
                  sheet
                      ? 0
                      : MediaQuery.sizeOf(context).width >= 360
                      ? CareTokens.section
                      : CareTokens.inset,
                  sheet ? 12 : 20,
                  sheet
                      ? 0
                      : MediaQuery.sizeOf(context).width >= 360
                      ? CareTokens.section
                      : CareTokens.inset,
                  32,
                ),
                child: sheet
                    ? CareFormSheet(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: children,
                        ),
                      )
                    : Column(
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
