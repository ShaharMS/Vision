package vision.ds.specifics;

/**
	Presets for trading search effort against output quality in algorithms that expose such a choice.
**/
enum AlgorithmSettings {
	/**Lowest quality, best performance**/
	VeryLow_VeryFast;
	/**Low quality, great performance**/
	Low_Fast;
	/**Medium quality, Medium performance**/
	Medium_Intermediate;
	/**High quality, worse performance**/
	High_Slow;
	/**Highest quality, worst performance**/
	VeryHigh_VerySlow;
}
