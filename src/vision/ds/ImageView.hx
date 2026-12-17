package vision.ds;

import vision.ds.specifics.ViewRegion;
import vision.ds.specifics.ViewShape;
import vision.exceptions.VisionError;

/**
	A mutable, bounded selection of image pixels, stored independently of image pixels.

	All coordinates use image space: x increases to the right and y increases downward.
	A view does not crop the image, change its dimensions, or move its coordinate origin.
	For example, a view beginning at (20, 30) still addresses its first pixel as (20, 30).
	Bounds may extend outside an image; image operations clip them to that image's extent.
	A zero width or height selects nothing. Removing an image's view, or setting it to
	`null`, selects the whole image instead.

	Rectangles select their entire half-open bounds. Ellipses, rhombi and polygonal
	contours test the center (x + 0.5, y + 0.5) of each pixel. Masks and predicates
	select individual integer pixel coordinates. Selections are binary: they do not
	provide fractional coverage or antialiased edges. Bounds enclose the selection
	but do not guarantee that any enclosed pixel is selected.

	`Image.setView()` retains this object. Sharing a view between images means edits
	to it affect subsequent operations on every image referencing it. Compositions
	and transformed views also retain their source views and follow their changes.
	Use `snapshot()` when independent selection state is required. Acceleration
	batches snapshot the initial selection and every queued `setView()` selection.

	Geometric primitives use constant storage; contours use storage proportional to
	their vertices; mutable masks use one bit per bounded pixel. Image operations cache
	complex selections as one 32-bit membership word per pixel of the bounding rectangle
	clipped to the image. That cache can also supply a GPU mask. Rectangular views need
	no membership mask. Smaller bounds reduce membership traversal and GPU dispatch,
	although operations may still need full image allocation or copies.

	Pixel reads still address the whole image. Selection-aware drawing and manipulation
	restrict destination writes; a convolution may read neighboring pixels outside the
	selection. See individual image and acceleration operations for canvas changes such
	as resizing and cropping.
**/
class ImageView {
	/**
		Left edge of the bounding rectangle in image coordinates, inclusive.
		May be negative. This is a bound, not necessarily the first selected pixel.
		Read-only; use `setBounds()` for primitives or edit the source geometry.
	**/
	public var x(get, never):Int;
	/**
		Top edge of the bounding rectangle in image coordinates, inclusive.
		May be negative. Increasing y moves downward. This is a bound, not necessarily
		a selected row. Composed views refresh this value from their sources on access.
	**/
	public var y(get, never):Int;
	/**
		Nonnegative width of the bounding rectangle, in pixels.
		The right edge `x + width` is exclusive. Zero means an empty selection.
		For nonrectangular views this includes unselected pixels inside the bounds.
	**/
	public var width(get, never):Int;
	/**
		Nonnegative height of the bounding rectangle, in pixels.
		The bottom edge `y + height` is exclusive. Zero means an empty selection.
		This describes the extent of the bounds, not the number of selected rows.
	**/
	public var height(get, never):Int;
	/**
		A per-view change token used to detect stale geometry and cached membership.
		Compare it with a previously saved value from this same object using equality.
		It is not a global identifier, timestamp, selected-pixel count, or content hash;
		separate views may have equal revisions while selecting different pixels.

		Mutation methods and `invalidate()` advance the token even if membership happens
		not to change. A composed view observes source revisions lazily when its properties
		or membership are accessed and then advances its own token. Merely reading a
		primitive does not advance it. Integer wraparound is possible; do not rely on
		ordering, an exact increment count, or persistence across serialization.
	**/
	public var revision(get, never):Int;
	/**
		Returns a new rectangle enclosing this region in image coordinates.
		The rectangle is not clipped to any image and may contain unselected pixels.
		Editing the returned rectangle does not modify this view. Source changes are
		reflected when the bounds of a composed or transformed view are next read.
	**/
	public var bounds(get, never):Rectangle;

	var area:Rectangle;
	var shape:ViewShape;
	var generation = 0;
	var maskShared = false;
	var leftRevision = -1;
	var rightRevision = -1;
	var cached:Null<ViewRegion>;
	var cachedWidth = -1;
	var cachedHeight = -1;
	var cachedRevision = -1;

	/**
		Creates a rectangular selection with half-open bounds:
		`x <= pixelX < x + width` and `y <= pixelY < y + height`.
		The default constructor creates an empty region, not a whole-image selection.

		@param x Inclusive left edge in image coordinates; may be negative.
		@param y Inclusive top edge in image coordinates; may be negative.
		@param width Nonnegative horizontal extent in pixels. Zero selects nothing.
		@param height Nonnegative vertical extent in pixels. Zero selects nothing.
		@throws VisionError If either dimension is negative or the right or bottom edge
		cannot be represented as an Int.
	**/
	public function new(x:Int = 0, y:Int = 0, width:Int = 0, height:Int = 0) {
		area = checkedBounds(x, y, width, height);
		shape = RectangleRegion;
	}

	/**
		Creates the same rectangular selection as `new ImageView(x, y, width, height)`.
		All pixels in the half-open bounds are selected. No pixel mask is allocated.

		@param x Inclusive left edge in image coordinates.
		@param y Inclusive top edge in image coordinates.
		@param width Nonnegative width in pixels.
		@param height Nonnegative height in pixels.
		@return A new independent rectangular view.
		@throws VisionError If dimensions are negative or bounds overflow Int.
	**/
	public static function rectangle(x:Int, y:Int, width:Int, height:Int):ImageView {
		return new ImageView(x, y, width, height);
	}

	/**
		Creates an axis-aligned ellipse inscribed in the supplied bounds.
		A pixel is selected when its center's normalized squared distance from the center is at most one.
		The shape is centered at (x + width / 2, y + height / 2). An empty bound selects nothing.

		@param x Left edge of the enclosing rectangle in image coordinates.
		@param y Top edge of the enclosing rectangle in image coordinates.
		@param width Nonnegative width of the enclosing rectangle.
		@param height Nonnegative height of the enclosing rectangle.
		@return A new independent view whose geometry can be changed with `setBounds()`.
		@throws VisionError If dimensions are negative or bounds overflow Int.
	**/
	public static function ellipse(x:Int, y:Int, width:Int, height:Int):ImageView {
		final view = new ImageView(x, y, width, height);
		view.shape = EllipseRegion;
		return view;
	}

	/**
		Creates an axis-aligned rhombus (diamond) inscribed in the supplied bounds.
		A pixel is selected when its center's sum of the absolute normalized distances from the center is at most one.
		The shape is centered at (x + width / 2, y + height / 2). An empty bound selects nothing.

		@param x Left edge of the enclosing rectangle in image coordinates.
		@param y Top edge of the enclosing rectangle in image coordinates.
		@param width Nonnegative width of the enclosing rectangle.
		@param height Nonnegative height of the enclosing rectangle.
		@return A new independent view whose geometry can be changed with `setBounds()`.
		@throws VisionError If dimensions are negative or bounds overflow Int.
	**/
	public static function rhombus(x:Int, y:Int, width:Int, height:Int):ImageView {
		final view = new ImageView(x, y, width, height);
		view.shape = RhombusRegion;
		return view;
	}

	/**
		Creates a polygon with optional hole contours, using the even-odd fill rule.
		Each contour closes automatically; do not repeat its first point unless desired.
		Crossing any contour toggles membership, so winding direction does not matter.
		Nested or overlapping contours toggle again rather than being combined by union.
		Points and arrays are copied; later edits to the supplied data have no effect.

		@param points Outer contour, containing at least three finite image-space points.
		@param holes Additional closed contours, each containing at least three points.
		@return A new view enclosing all contours, sampled at pixel centers.
		@throws VisionError If a contour has fewer than three points, coordinates are
		nonfinite or outside Int range, or the enclosing bounds overflow Int.
	**/
	public static function polygon(points:Array<Point2D>, ?holes:Array<Array<Point2D>>):ImageView {
		final rings = [points];
		if (holes != null) for (hole in holes) rings.push(hole);
		return path(rings);
	}

	/**
		Creates a selection from closed polygonal contours using the even-odd fill rule.
		Each contour's last point connects to its first point automatically. Membership
		is determined at pixel centers by toggling at each contour crossing. Winding
		order does not matter; nested contours can form holes. This is a polygonal path:
		curves must be flattened into points before calling this function.

		@param contours Contours to copy, each containing at least three finite points
		in image coordinates. An empty array creates an empty selection at (0, 0).
		@return A new view; later changes to input arrays or points do not affect it.
		@throws VisionError If any contour or its computed bounds are invalid.
		@see setContours
	**/
	public static function path(contours:Array<Array<Point2D>>):ImageView {
		final view = new ImageView();
		view.setContours(contours);
		return view;
	}

	/**
		Allocates a mutable binary selection, initially with every pixel unselected.
		Storage uses `ceil(width * height / 8)` bytes, independent of selected-pixel count.
		Use `setMaskPixel()` with image coordinates to change individual bits. Its bounds
		stay fixed; `setBounds()` is not supported for masks.

		@param x Inclusive left edge of the mask in image coordinates.
		@param y Inclusive top edge of the mask in image coordinates.
		@param width Nonnegative width of the allocated mask.
		@param height Nonnegative height of the allocated mask.
		@return A new empty mask view.
		@throws VisionError If bounds are invalid or the pixel count exceeds Int range.
	**/
	public static function mask(x:Int, y:Int, width:Int, height:Int):ImageView {
		final view = new ImageView(x, y, width, height);
		final count = width * 1.0 * height;
		if (count > 0x7fffffff) throw invalid("Mask is too large");
		view.shape = Mask(new ByteArray(Std.int(Math.ceil(count / 8))));
		return view;
	}

	/**
		Copies alpha values from the entire source image into a new binary mask.
		Source pixel (column, row) maps to selection coordinate (x + column, y + row).
		The source image's active view does not restrict these reads. Source colors and
		later source-image edits do not affect the resulting mask. Alpha is thresholded,
		not retained as fractional selection coverage.

		@param image Image supplying alpha values and mask dimensions.
		@param x Image-space x coordinate at which source column zero is placed.
		@param y Image-space y coordinate at which source row zero is placed.
		@param threshold Inclusive alpha threshold in [0, 255]. The default 1 selects
		all nontransparent pixels; 0 selects even fully transparent pixels.
		@return A mutable mask with the source image's width and height.
		@throws VisionError If the threshold or mask bounds are invalid, or the mask is too large.
	**/
	public static function fromAlpha(image:Image, x:Int = 0, y:Int = 0, threshold:Int = 1):ImageView {
		if (threshold < 0 || threshold > 255) throw invalid("Alpha threshold must be in [0, 255]");
		final view = mask(x, y, image.width, image.height);
		for (row in 0...image.height)
			for (column in 0...image.width)
				view.setMaskPixel(x + column, y + row, image.getPixel(column, row).alpha >= threshold);
		return view;
	}

	/**
		Creates a procedural binary selection restricted to a copied bounding rectangle.
		The callback receives integer image coordinates, not coordinates relative to bounds.
		It is never called for coordinates outside those bounds. Direct `contains()` calls
		invoke it immediately; image operations cache a rasterized mask, and GPU operations
		upload that mask instead of executing Haxe callbacks on the GPU.

		Keep the callback deterministic and free of side effects. Its evaluation order and
		number of calls are not an API guarantee. After changing captured state, call
		`invalidate()` before using the view again so image operations rebuild their caches.
		Taking a snapshot evaluates the bounded predicate synchronously into a bit mask.

		@param bounds Finite rectangular domain; copied rather than retained by reference.
		@param test Returns true for selected image pixels within that domain.
		@return A new procedural view.
		@throws VisionError If the supplied bounds are invalid.
	**/
	public static function predicate(bounds:Rectangle, test:(Int, Int)->Bool):ImageView {
		final view = new ImageView(bounds.x, bounds.y, bounds.width, bounds.height);
		view.shape = Predicate(test);
		return view;
	}

	/**
		Replaces the bounds of a rectangle, ellipse or rhombus without changing its kind.
		Shared images and views derived from this object observe the new geometry on their
		next operation. Invalidates membership caches and advances `revision`.

		@param x New inclusive left edge in image coordinates.
		@param y New inclusive top edge in image coordinates.
		@param width New nonnegative width; zero makes the selection empty.
		@param height New nonnegative height; zero makes the selection empty.
		@return This view for chaining.
		@throws VisionError If the view is not a rectangle, ellipse or rhombus, or the
		supplied bounds are invalid. Use `translate()` to derive an offset view of other kinds.
	**/
	public function setBounds(x:Int, y:Int, width:Int, height:Int):ImageView {
		switch shape {
			case RectangleRegion, EllipseRegion, RhombusRegion:
				area = checkedBounds(x, y, width, height);
			default: throw invalid("setBounds requires a geometric primitive");
		}
		invalidate();
		return this;
	}

	/**
		Replaces this view's shape with closed polygonal contours, regardless of its
		previous shape. Uses the same pixel-center sampling and even-odd rule as `path()`.
		Copies every contour and point, recomputes enclosing integer bounds, advances
		`revision`, and invalidates cached membership. Existing compositions referencing
		this object follow the replacement; existing snapshots remain independent.

		@param contours New contours, each with at least three finite image-space points.
		An empty array produces an empty selection at (0, 0).
		@return This view for chaining.
		@throws VisionError If a contour has fewer than three points, a coordinate is
		invalid, or the enclosing bounds cannot be represented.
	**/
	public function setContours(contours:Array<Array<Point2D>>):ImageView {
		var left = Math.POSITIVE_INFINITY, top = Math.POSITIVE_INFINITY;
		var right = Math.NEGATIVE_INFINITY, bottom = Math.NEGATIVE_INFINITY;
		final rings:Array<Array<Point2D>> = [];
		for (contour in contours) {
			if (contour.length < 3) throw invalid("A contour requires at least three points");
			final ring:Array<Point2D> = [];
			for (point in contour) {
				checkedCoordinate(point.x);
				checkedCoordinate(point.y);
				left = Math.min(left, point.x);
				top = Math.min(top, point.y);
				right = Math.max(right, point.x);
				bottom = Math.max(bottom, point.y);
				ring.push(new Point2D(point.x, point.y));
			}
			rings.push(ring);
		}
		area = rings.length == 0 ? checkedBounds(0, 0, 0, 0)
			: checkedBounds(Math.floor(left), Math.floor(top), checkedCoordinate(Math.ceil(right) * 1.0 - Math.floor(left)), checkedCoordinate(Math.ceil(bottom) * 1.0 - Math.floor(top)));
		shape = Contours(rings);
		maskShared = false;
		invalidate();
		return this;
	}

	/**
		Changes one pixel of a mutable bit mask and invalidates cached membership.
		Coordinates are absolute image coordinates: for a mask at (20, 30), its first bit
		is addressed as (20, 30), not (0, 0). Changes advance `revision`, even when the
		bit already has the requested value. Snapshot storage is copied on the first
		subsequent edit when necessary to keep snapshots independent.

		@param x Image-space pixel column inside the mask bounds.
		@param y Image-space pixel row inside the mask bounds.
		@param selected True to include the pixel, false to exclude it.
		@throws VisionError If this is not a mask or the pixel lies outside its bounds.
	**/
	public function setMaskPixel(x:Int, y:Int, selected:Bool):Void {
		if (!inside(area, x, y)) throw invalid("Mask pixel lies outside its bounds");
		switch shape {
			case Mask(bits):
				if (maskShared) {
					bits = bits.sub(0, bits.length);
					shape = Mask(bits);
					maskShared = false;
				}
				final index = (y - area.y) * area.width + x - area.x;
				final byte = index >> 3;
				final bit = 1 << (index & 7);
				bits[byte] = selected ? bits[byte] | bit : bits[byte] & ~bit;
			default: throw invalid("setMaskPixel requires a mask view");
		}
		invalidate();
	}

	/**
		Marks cached membership as stale and advances this view's `revision`.
		Call this after modifying external state captured by a procedural predicate.
		The next image operation rebuilds its clipped membership mask and any corresponding
		GPU mask. Direct `contains()` queries already evaluate predicates without a cache.
		Composed views detect the revision change on their next access.

		This does not change geometry, recompute predicate bounds, or evaluate the callback
		immediately. Built-in mutation methods call it automatically. Frozen snapshots
		remain unchanged, including snapshots already recorded by acceleration batches.
	**/
	public function invalidate():Void {
		generation++;
		cached = null;
	}

	/**
		Selects pixels selected by either this view or `other`.
		The bounds enclose both nonempty operands.

		Neither operand is modified or copied. The returned composition retains both
		views and follows their later edits. Membership remains binary.

		@param other Region to combine in the same image coordinate space.
		@return A new live composition; use `snapshot()` to freeze it.
	**/
	public function union(other:ImageView):ImageView return combine(Union(this, other));
	/**
		Selects only pixels selected by both this view and `other`.
		The bounds are the intersection of the operand bounds; disjoint bounds are empty.

		Neither operand is modified or copied. The returned composition retains both
		views and follows their later edits. Membership remains binary.

		@param other Region to combine in the same image coordinate space.
		@return A new live composition; use `snapshot()` to freeze it.
	**/
	public function intersect(other:ImageView):ImageView return combine(Intersection(this, other));
	/**
		Selects pixels selected by this view but not by `other`.
		Retains this view's bounds even when subtraction leaves no selected pixels.

		Neither operand is modified or copied. The returned composition retains both
		views and follows their later edits. Membership remains binary.

		@param other Region to combine in the same image coordinate space.
		@return A new live composition; use `snapshot()` to freeze it.
	**/
	public function subtract(other:ImageView):ImageView return combine(Difference(this, other));

	/**
		Creates the complement of this selection within an explicit finite rectangle.
		Pixels outside that rectangle are always unselected, including pixels outside
		this view's original bounds. Inside the rectangle, previously unselected pixels
		become selected and selected pixels become unselected.

		@param bounds Domain of the complement, copied at construction. Later source
		edits affect membership but do not change this fixed domain.
		@return A new live view referencing this view; this view is not modified.
		@throws VisionError If the supplied bounds are invalid.
	**/
	public function invert(bounds:Rectangle):ImageView {
		final view = new ImageView(bounds.x, bounds.y, bounds.width, bounds.height);
		view.shape = Complement(this);
		return view;
	}

	/**
		Creates a translated live view without moving image pixels or modifying this view.
		Result pixel (x, y) tests source membership at (x - horizontalOffset, y - verticalOffset). The result follows
		later source changes, including changes to its bounds.

		@param horizontalOffset Horizontal offset in pixels; positive moves right.
		@param verticalOffset Vertical offset in pixels; positive moves down.
		@return A new view referencing this source; no selection mask is copied here.
		@throws VisionError When refreshed bounds or translated coordinates overflow Int.
	**/
	public function translate(horizontalOffset:Int, verticalOffset:Int):ImageView return combine(Translated(this, horizontalOffset, verticalOffset));

	/**
		Creates a scaled live view about image coordinate (0, 0), not the view's center.
		Positions and extents both scale. Bounds round outward with floor/ceil. Membership
		at result pixel (x, y) queries source pixel (floor((x + 0.5) / scaleX),
		floor((y + 0.5) / scaleY)); this uses discrete source membership and does not
		interpolate coverage. Later source changes are reflected in the result.

		@param scaleX Finite nonnegative horizontal factor. Zero produces an empty extent.
		@param scaleY Finite nonnegative vertical factor. Zero produces an empty extent.
		@return A new live view without modifying this view or image pixels.
		@throws VisionError If a factor is negative or nonfinite, or refreshed bounds overflow Int.
	**/
	public function scale(scaleX:Float, scaleY:Float):ImageView {
		if (!Math.isFinite(scaleX) || !Math.isFinite(scaleY) || scaleX < 0 || scaleY < 0) throw invalid("Invalid view scale");
		return combine(Scaled(this, scaleX, scaleY));
	}

	/**
		Creates a new live composition. The enclosing bounds are derived lazily from the operands.
	**/
	function combine(shape:ViewShape):ImageView {
		final view = new ImageView();
		view.shape = shape;
		return view;
	}

	/**
		Tests whether an integer image-space pixel belongs to this selection.
		Returns false outside the view's bounds. This does not check the dimensions of
		any image: a view may contain coordinates outside the image it is used with.
		Geometric contours test pixel centers, while masks address individual bits.

		Procedural predicates are evaluated directly, without using an image's compiled
		membership cache. Consequently captured-state changes can affect this query before
		`invalidate()` is called, while cached image operations still use older membership.
		Always invalidate a predicate after changing its dependencies to keep both consistent.

		@param x Image-space pixel column.
		@param y Image-space pixel row.
		@return True if selected, false otherwise.
	**/
	public function contains(x:Int, y:Int):Bool {
		refresh();
		if (!inside(area, x, y)) return false;
		switch shape {
			case RectangleRegion: return true;
			case EllipseRegion:
				final horizontalOffset = (x + 0.5 - area.x) * 2 / area.width - 1;
				final verticalOffset = (y + 0.5 - area.y) * 2 / area.height - 1;
				return horizontalOffset * horizontalOffset + verticalOffset * verticalOffset <= 1;
			case RhombusRegion:
				return Math.abs((x + 0.5 - area.x) * 2 / area.width - 1)
					+ Math.abs((y + 0.5 - area.y) * 2 / area.height - 1) <= 1;
			case Contours(rings): return inContours(rings, x + 0.5, y + 0.5);
			case Mask(bits):
				final index = (y - area.y) * area.width + x - area.x;
				return (bits[index >> 3] & (1 << (index & 7))) != 0;
			case Predicate(test): return test(x, y);
			case Union(left, right): return left.contains(x, y) || right.contains(x, y);
			case Intersection(left, right): return left.contains(x, y) && right.contains(x, y);
			case Difference(left, right): return left.contains(x, y) && !right.contains(x, y);
			case Complement(source): return !source.contains(x, y);
			case Translated(source, horizontalOffset, verticalOffset): return source.contains(x - horizontalOffset, y - verticalOffset);
			case Scaled(source, horizontalScale, verticalScale): return source.contains(Math.floor((x + 0.5) / horizontalScale), Math.floor((y + 0.5) / verticalScale));
		}
	}

	/**
		Creates selection state independent of subsequent edits to this view and its sources.
		Copies contour coordinates and recursively snapshots compositions. Masks share
		storage until either copy is edited, then copy on write. Procedural predicates
		are evaluated synchronously across their full bounds into binary masks; captured
		external objects are not retained as live predicate dependencies in the snapshot.

		This copies no image pixels and is not an image crop. Already compiled immutable
		membership data can be shared safely. The returned view can still be edited with
		applicable mutation methods; "snapshot" means independence from the source, not
		an immutable object. Acceleration uses snapshots when views are queued.

		@return A new independent view with the same current membership.
		@throws VisionError If rasterizing a procedural selection exceeds mask limits.
	**/
	public function snapshot():ImageView {
		refresh();
		final copy = new ImageView(area.x, area.y, area.width, area.height);
		copy.shape = switch shape {
			case Contours(rings): Contours([for (ring in rings) [for (p in ring) new Point2D(p.x, p.y)]]);
			case Mask(bits):
				maskShared = copy.maskShared = true;
				Mask(bits);
			case Predicate(_):
				final raster = mask(area.x, area.y, area.width, area.height);
				for (y in area.y...area.y + area.height)
					for (x in area.x...area.x + area.width) raster.setMaskPixel(x, y, contains(x, y));
				raster.shape;
			case Union(left, right): Union(left.snapshot(), right.snapshot());
			case Intersection(left, right): Intersection(left.snapshot(), right.snapshot());
			case Difference(left, right): Difference(left.snapshot(), right.snapshot());
			case Complement(source): Complement(source.snapshot());
			case Translated(source, horizontalOffset, verticalOffset): Translated(source.snapshot(), horizontalOffset, verticalOffset);
			case Scaled(source, horizontalScale, verticalScale): Scaled(source.snapshot(), horizontalScale, verticalScale);
			default: shape;
		}
		copy.generation = generation;
		copy.leftRevision = leftRevision;
		copy.rightRevision = rightRevision;
		copy.cached = cached;
		copy.cachedWidth = cachedWidth;
		copy.cachedHeight = cachedHeight;
		copy.cachedRevision = cachedRevision;
		return copy;
	}

	/** Compiles this view within image bounds. Rectangles need no mask allocation. **/
	@:allow(vision)
	function compile(width:Int, height:Int):ViewRegion {
		refresh();
		if (cached != null && cachedWidth == width && cachedHeight == height && cachedRevision == generation) return cached;
		final left = Std.int(Math.max(0, Math.min(width, area.x)));
		final top = Std.int(Math.max(0, Math.min(height, area.y)));
		final right = Std.int(Math.max(left, Math.min(width, area.x + area.width)));
		final bottom = Std.int(Math.max(top, Math.min(height, area.y + area.height)));
		final bounds:Rectangle = {x: left, y: top, width: right - left, height: bottom - top};
		var pixels:Null<ByteArray> = null;
		if (shape != RectangleRegion && bounds.width > 0 && bounds.height > 0) {
			final size = bounds.width * 1.0 * bounds.height * 4;
			if (size > 0x7fffffff) throw invalid("Compiled view is too large");
			pixels = new ByteArray(Std.int(size));
			for (y in top...bottom)
				for (x in left...right)
					if (contains(x, y)) pixels.setInt32(((y - top) * bounds.width + x - left) * 4, 1);
		}
		cached = new ViewRegion(bounds, pixels);
		cachedWidth = width;
		cachedHeight = height;
		cachedRevision = generation;
		return cached;
	}

	/**
		Synchronizes composite bounds with source revisions. A changed dependency invalidates the compiled membership cache.
	**/
	function refresh():Void {
		final children = switch shape {
			case Union(first, second), Intersection(first, second), Difference(first, second): [first, second];
			case Complement(source), Translated(source, _, _), Scaled(source, _, _): [source];
			default: return;
		};
		final left = children[0].revision;
		final right = children.length == 2 ? children[1].revision : -1;
		if (left == leftRevision && right == rightRevision) return;
		leftRevision = left;
		rightRevision = right;
		final firstBounds = children[0].bounds;
		area = switch shape {
			case Union(_, _):
				final secondBounds = children[1].bounds;
				if (firstBounds.width == 0 || firstBounds.height == 0) secondBounds;
				else if (secondBounds.width == 0 || secondBounds.height == 0) firstBounds;
				else {
					final x = Std.int(Math.min(firstBounds.x, secondBounds.x)), y = Std.int(Math.min(firstBounds.y, secondBounds.y));
					checkedBounds(x, y, checkedCoordinate(Math.max(firstBounds.x + firstBounds.width, secondBounds.x + secondBounds.width) - x * 1.0),
						checkedCoordinate(Math.max(firstBounds.y + firstBounds.height, secondBounds.y + secondBounds.height) - y * 1.0));
				}
			case Intersection(_, _):
				final secondBounds = children[1].bounds;
				final x = Std.int(Math.max(firstBounds.x, secondBounds.x)), y = Std.int(Math.max(firstBounds.y, secondBounds.y));
				checkedBounds(x, y, Std.int(Math.max(0, Math.min(firstBounds.x + firstBounds.width, secondBounds.x + secondBounds.width) - x)),
					Std.int(Math.max(0, Math.min(firstBounds.y + firstBounds.height, secondBounds.y + secondBounds.height) - y)));
			case Translated(_, horizontalOffset, verticalOffset): checkedBounds(checkedCoordinate(firstBounds.x * 1.0 + horizontalOffset), checkedCoordinate(firstBounds.y * 1.0 + verticalOffset), firstBounds.width, firstBounds.height);
			case Scaled(_, horizontalScale, verticalScale):
				final x = checkedCoordinate(Math.floor(firstBounds.x * horizontalScale)), y = checkedCoordinate(Math.floor(firstBounds.y * verticalScale));
				checkedBounds(x, y, checkedCoordinate(Math.ceil((firstBounds.x + firstBounds.width) * horizontalScale) - x),
					checkedCoordinate(Math.ceil((firstBounds.y + firstBounds.height) * verticalScale) - y));
			case Complement(_): area;
			default: firstBounds;
		};
		invalidate();
	}

	/**
		Casts a horizontal ray from the sample point. Each crossing toggles membership, so an odd total is inside.
	**/
	static function inContours(rings:Array<Array<Point2D>>, x:Float, y:Float):Bool {
		var selected = false;
		for (ring in rings) {
			var previous = ring[ring.length - 1];
			for (point in ring) {
				if ((point.y > y) != (previous.y > y)
					&& x < (previous.x - point.x) * (y - point.y) / (previous.y - point.y) + point.x) selected = !selected;
				previous = point;
			}
		}
		return selected;
	}

	/**
		Checks half-open rectangle membership without applying any shape mask.
	**/
	static inline function inside(bounds:Rectangle, x:Int, y:Int):Bool {
		return x >= bounds.x && y >= bounds.y && x < bounds.x + bounds.width && y < bounds.y + bounds.height;
	}

	/**
		Converts a finite value in signed Int range to an integer, or raises a view error.
	**/
	static function checkedCoordinate(value:Float):Int {
		if (!Math.isFinite(value) || value < -2147483648.0 || value > 2147483647.0) throw invalid("View coordinates overflow");
		return Std.int(value);
	}

	/**
		Builds the bounds after validating dimensions and exclusive edges.
	**/
	static function checkedBounds(x:Int, y:Int, width:Int, height:Int):Rectangle {
		if (width < 0 || height < 0 || x * 1.0 + width > 0x7fffffff || y * 1.0 + height > 0x7fffffff)
			throw invalid("Invalid view bounds");
		return {x: x, y: y, width: width, height: height};
	}

	/**
		Creates the shared error type for invalid selection geometry or mutation.
	**/
	static function invalid(message:String):VisionError return new VisionError(message, "Image view");

	function get_revision():Int { refresh(); return generation; }
	function get_bounds():Rectangle { refresh(); return {x: area.x, y: area.y, width: area.width, height: area.height}; }
	function get_x():Int { refresh(); return area.x; }
	function get_y():Int { refresh(); return area.y; }
	function get_width():Int { refresh(); return area.width; }
	function get_height():Int { refresh(); return area.height; }
	/**
		Returns `ImageView(x, y, width, height)` using the current enclosing bounds.
		Intended for diagnostics; does not encode the shape, membership or revision
		and cannot be used to reconstruct or compare selections.
	**/
	public function toString():String return 'ImageView($x, $y, $width, $height)';
}
