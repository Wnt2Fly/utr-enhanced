# DejaVu bitmap notice

The exact font file and the font version are unknown. `src/shipped/font40.h` begins "Pre-rasterized DejaVu Sans glyph coverage and original icon artwork." The tables are 95 glyphs, code points 32 through 126, at three pixel sizes, plus icon bitmaps in the same atlas. There is no `.ttf`, no `.otf`, no version string, and no rasterizer script in this repository. Git history of `font40.h` does not name a font file. This note does not invent a version.

One comparison was made against `/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf` from Ubuntu `fonts-dejavu-core` `2.37-8`. That file's name table says Version 2.37. Pillow's advance widths for that file at size 10 match the smallest of the three advance rows. They do not match the other two rows at integer sizes 6 through 35, and the ink boxes from that same measurement do not match any of the three rows. DejaVu Sans Mono from the same package does not match the advances. That is not an identification of the file or the version that was rasterized.

`licenses/DejaVu-copyright.txt` is included whole. It is the Debian machine-readable copyright file already shipped with the published beta archives. For `Files: *` it states the Bitstream Vera copyright, the trademark notice, the permission notice, and the line "DejaVu changes are in public domain." The `Files: debian/*` grant in that same file is GPL-2-or-later for Debian packaging scripts. Those scripts are not in this repository. The file is still copied whole so the Vera notice is not shortened.

The upstream license page <https://dejavu-fonts.github.io/License.html> was read for this note. Its opening paragraph says: "Fonts are © Bitstream (see below). DejaVu changes are in public domain." Those two sentences are the upstream notice that can be tied to the name "DejaVu Sans" in the source comment and to the ASCII repertoire, which is the Bitstream Vera repertoire. The Vera terms on that page match the terms already copied in `DejaVu-copyright.txt`.

The same upstream page also records a copyright to Tavmjong Bah for glyphs imported from the Arev fonts. That paragraph is not tied to these ASCII bitmaps. The atlas is printable ASCII. This note does not treat the Arev grant as the grant for these bitmaps, and it does not identify a font file that would show otherwise.

The icon bitmaps in the same atlas are described in the source comment as original artwork. No separate provenance record was found. If that comment is right, they are project artwork. This note cannot show that from anything except the comment.
