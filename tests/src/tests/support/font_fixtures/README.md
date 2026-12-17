# Portable shaping fixtures

These test-only subsets cover Noto Sans Bengali, Noto Sans Khmer, Noto Serif
Tibetan, Noto Sans Javanese, and Noto Sans Sinhala.
The adjacent license files give their attribution and redistribution terms.
The subsets retain layout tables and omit hint data and family naming records.
The Bengali and Khmer subsets pin weight to 400. The fixture strings and HarfBuzz glyph positions appear
in PortableTextTest.

The samples can be regenerated with HarfBuzz tools using the matching Noto
fonts. When updating a fixture, verify the remapped glyph indices
against hb-shape.

```sh
hb-subset --text='শক্তি' --layout-features='*' --variations=wght=400 --no-hinting \
  --name-IDs=0,13,14 --output-file=Bengali.ttf 'NotoSansBengali[wght].ttf'
hb-subset --text='ភាសាខ្មែរ' --layout-features='*' --variations=wght=400 --no-hinting \
  --name-IDs=0,13,14 --output-file=Khmer.ttf 'NotoSansKhmer[wght].ttf'
hb-shape --no-glyph-names Bengali.ttf 'শক্তি'
hb-shape --no-glyph-names Khmer.ttf 'ភាសាខ្មែរ'
```

The Universal Shaping samples keep U+25CC to test isolated marks. Use the
sample text `བཱིབཱཱིི` for Tibetan, `ꦏꦺ ꦶ` for Javanese, and
`ශ්‍රී කො කො අා` for Sinhala.

```sh
hb-subset --text='ꦏꦺ ꦶ' --unicodes+=25CC --layout-features='*' --no-hinting \
  --name-IDs=0,13,14 --output-file=Javanese.ttf 'NotoSansJavanese[wght].ttf'
hb-shape --no-glyph-names Javanese.ttf 'ꦶ'
```
