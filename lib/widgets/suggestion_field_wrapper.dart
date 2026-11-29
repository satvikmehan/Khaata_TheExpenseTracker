import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

class SuggestionFieldWrapper extends StatefulWidget {
  final TextEditingController controller;
  final List<String> Function(String query) suggestionsProvider;
  final ValueChanged<String>? onSuggestionSelected;
  final Widget child;

  const SuggestionFieldWrapper({
    super.key,
    required this.controller,
    required this.suggestionsProvider,
    this.onSuggestionSelected,
    required this.child,
  });

  @override
  State<SuggestionFieldWrapper> createState() => _SuggestionFieldWrapperState();
}

class _SuggestionFieldWrapperState extends State<SuggestionFieldWrapper> {
  bool _hasFocus = false;

  @override
  Widget build(BuildContext context) {
    return Focus(
      onFocusChange: (focused) {
        if (mounted && _hasFocus != focused) {
          setState(() => _hasFocus = focused);
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          widget.child,
          if (_hasFocus)
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: widget.controller,
              builder: (context, value, _) {
                final suggestions = widget.suggestionsProvider(value.text);
                if (suggestions.isEmpty) {
                  return const SizedBox.shrink();
                }

                return Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: suggestions.map((item) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 6.0),
                          child: ActionChip(
                            label: Text(
                              item,
                              style: TextStyle(
                                fontSize: 12.0,
                                fontWeight: FontWeight.w600,
                                color: context.textPrimary,
                              ),
                            ),
                            backgroundColor: context.bgSubtle,
                            side: BorderSide(color: context.borderStrong),
                            padding: const EdgeInsets.symmetric(horizontal: 4.0),
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              widget.controller.value = TextEditingValue(
                                text: item,
                                selection: TextSelection.collapsed(offset: item.length),
                              );
                              widget.onSuggestionSelected?.call(item);
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

