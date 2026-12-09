import 'package:flutter/material.dart';

import 'care_notebook_palette.dart';
import 'care_transparency.dart';

/// One static, viewport-sized color wash; reading surfaces remain fully opaque.
class CareNotebookBackdrop extends StatelessWidget {
  const CareNotebookBackdrop({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: CareNotebookColors.washMiddle,
          gradient: CareTransparency.opaqueOf(context)
              ? null
              : const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    CareNotebookColors.washTop,
                    CareNotebookColors.washMiddle,
                    CareNotebookColors.washBottom,
                  ],
                  stops: [0, .48, 1],
                ),
        ),
        child: child,
      ),
    ),
  );
}
