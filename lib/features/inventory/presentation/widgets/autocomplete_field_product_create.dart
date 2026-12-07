import 'package:flutter/material.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';

class OpenAutocompleteField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final List<String> options;
  final IconData icon;
  final VoidCallback? onSelectedAction;

  const OpenAutocompleteField({
    super.key,
    required this.controller,
    required this.label,
    required this.options,
    required this.icon,
    this.onSelectedAction,
  });

  @override
  State<OpenAutocompleteField> createState() => _OpenAutocompleteFieldState();
}

class _OpenAutocompleteFieldState extends State<OpenAutocompleteField> {
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return RawAutocomplete<String>(
          textEditingController: widget.controller,
          focusNode: _focusNode,
          optionsBuilder: (TextEditingValue textEditingValue) {
            if (textEditingValue.text == '') return widget.options;
            return widget.options.where((String option) {
              return option.toLowerCase().contains(
                textEditingValue.text.toLowerCase(),
              );
            });
          },
          fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
            return TextField(
              controller: controller,
              focusNode: focusNode,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => onFieldSubmitted(),
              decoration: InputDecoration(
                labelText: widget.label,
                filled: true,
                fillColor: AppColors.gray50,
                prefixIcon: Icon(
                  widget.icon,
                  size: 20,
                  color: AppColors.gray500,
                ),
                suffixIcon: const Icon(
                  Icons.arrow_drop_down,
                  color: AppColors.gray500,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppColors.bgBrand, width: 2),
                ),
              ),
            );
          },
          optionsViewBuilder: (context, onSelected, options) {
            return Align(
              alignment: Alignment.topLeft,
              child: Material(
                elevation: 4.0,
                color: Colors.white,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(12),
                  ),
                ),
                child: Container(
                  width: constraints.maxWidth,
                  constraints: const BoxConstraints(maxHeight: 200),
                  child: ListView.builder(
                    padding: EdgeInsets.zero,
                    shrinkWrap: true,
                    itemCount: options.length,
                    itemBuilder: (context, index) {
                      final option = options.elementAt(index);
                      return InkWell(
                        onTap: () {
                          onSelected(option);
                          if (widget.onSelectedAction != null) {
                            widget.onSelectedAction!();
                          } else {
                            FocusScope.of(context).nextFocus();
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Text(option),
                        ),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
