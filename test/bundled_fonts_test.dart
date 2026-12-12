import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/src/google_fonts_base.dart'
    show findFamilyWithVariantAssetPath;
import 'package:google_fonts/src/google_fonts_family_with_variant.dart';
import 'package:google_fonts/src/google_fonts_variant.dart';

void main() {
  test(
    'offline release bundles every Google Font variant used by Fitrah',
    () async {
      final assets = Directory(
        'assets/google_fonts',
      ).listSync().whereType<File>().map((file) => file.path).toList();
      final variants = <(String, FontWeight)>[
        ('Outfit', FontWeight.w400),
        ('Outfit', FontWeight.w500),
        ('Outfit', FontWeight.w600),
        ('Outfit', FontWeight.w700),
        ('Outfit', FontWeight.w800),
        ('Outfit', FontWeight.w900),
        ('Montserrat', FontWeight.w300),
        ('Satisfy', FontWeight.w400),
      ];

      for (final (family, weight) in variants) {
        final path = findFamilyWithVariantAssetPath(
          GoogleFontsFamilyWithVariant(
            family: family,
            googleFontsVariant: GoogleFontsVariant(
              fontWeight: weight,
              fontStyle: FontStyle.normal,
            ),
          ),
          assets,
        );
        expect(path, isNotNull, reason: '$family $weight must be bundled');
      }
    },
  );
}
