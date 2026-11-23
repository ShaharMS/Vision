package vision.formats._internal;

import vision.formats._internal.fonts.FontData;
import vision.formats._internal.fonts.FontTable;
import vision.formats._internal.fonts.Sfnt;

/** Reads a CFF-flavored OpenType font. TrueType-flavored files use Ttf. **/
@:noCompletion
class Otf {
	/**
		Reads the SFNT directory and constructs shared font data, including the outline flavor detected from its tables.
	**/
	public static function read(source:FontTable, family:String):FontData {
		return new FontData(Sfnt.read(source, family), family);
	}
}
