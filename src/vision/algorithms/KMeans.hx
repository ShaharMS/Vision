package vision.algorithms;

import vision.ds.Color;
import vision.ds.Image;
import vision.ds.specifics.ColorCluster;
import vision.exceptions.Unimplemented;
import vision.exceptions.ClusteringError;

using vision.tools.MathTools;
using vision.tools.ArrayTools;

/**
	Partitions values by alternating assignment and averaging. Start with
	random distinct centers. Assign each value to the nearest center, recompute
	centers from their assigned values, and repeat until movement is within the
	convergence tolerance. A center with no members retains its previous value.
**/
class KMeans {
	static inline var MAX_ITERATIONS:Int = 1000;

	/**
		Groups values with the supplied distance and averaging functions. The averaging function receives nonempty groups. Stops when every center moves by at most 0.01, or at the iteration limit.
	**/
	public static function generateClustersUsingConvergence<T>(values:Array<T>, clusterAmount:Int, distanceFunction:(T, T) -> Float, averageFunction:Array<T>->T):Array<Array<T>> {
		if (values.length == 0) {
			#if vision_quiet
			return [];
			#else
			throw new ClusteringError("Cannot cluster empty array.", "KMeans Error");
			#end
		}
		if (clusterAmount <= 0) {
			#if vision_quiet
			return [];
			#else
			throw new ClusteringError("Cluster amount must be positive.", "KMeans Error");
			#end
		}

		var clusterCenters = pickElementsAtRandom(values.copy(), clusterAmount, true);

		// We don't use clusterAmount in case where the image doesnt have enough distinct colors to satisfy
		// the requested amount
		var clusters = [for (i in 0...clusterCenters.length) new Array<T>()];

		var converged = false;
		var iterations = 0;
		while (!converged) {
			iterations++;
			if (iterations > MAX_ITERATIONS) {
				#if vision_quiet
				return clusters;
				#else
				throw new ClusteringError("KMeans failed to converge after " + MAX_ITERATIONS + " iterations.", "KMeans Error");
				#end
			}

			for (i in 0...clusters.length)
				clusters[i] = [];

			for (value in values) {
				var smallestDistanceIndex = 0;
				var smallestDistance = distanceFunction(value, clusterCenters[0]);
				for (j in 1...clusterCenters.length) {
					var currentDistance = distanceFunction(value, clusterCenters[j]);
					if (currentDistance < smallestDistance) {
						smallestDistance = currentDistance;
						smallestDistanceIndex = j;
					}
				}
				clusters[smallestDistanceIndex].push(value);
			}

			// Compute new cluster centers, keeping old center if cluster is empty
			var newClusterCenters:Array<T> = [];
			for (i in 0...clusters.length) {
				if (clusters[i].length == 0) {
					newClusterCenters.push(clusterCenters[i]); // Keep old center for empty cluster
				} else {
					newClusterCenters.push(averageFunction(clusters[i]));
				}
			}

			converged = true;
			for (i in 0...newClusterCenters.length) {
				if (distanceFunction(clusterCenters[i], newClusterCenters[i]) > 0.01) converged = false;
			}
			clusterCenters = newClusterCenters;
		}

		return clusters;
	}

	/**
		Clusters distinct source colors and returns each group with its centroid. Repeated image pixels of the same color do not increase its weight.
	**/
	public static function getImageColorClusters(image:Image, clusterAmount:Int = 16):Array<ColorCluster> {
        var imageColors = image.toArray().distinct();
		if (imageColors.length == 0) {
			#if vision_quiet
			return [];
			#else
			throw new ClusteringError("Cannot cluster image with no colors.", "KMeans Error");
			#end
		}

        var clusterCenters = pickElementsAtRandom(imageColors.copy(), clusterAmount, true);

		// We don't use clusterAmount in case where the image doesnt have enough distinct colors to satisfy
		// the requested amount
		var clusters = [for (i in 0...clusterCenters.length) new ColorCluster(clusterCenters[i], [])];

		var converged = false;
		var iterations = 0;
		while (!converged) {
			iterations++;
			if (iterations > MAX_ITERATIONS) {
				#if vision_quiet
				return clusters;
				#else
				throw new ClusteringError("KMeans failed to converge after " + MAX_ITERATIONS + " iterations.", "KMeans Error");
				#end
			}

            // Reset cluster items
			for (i in 0...clusters.length)
				clusters[i].items = [];

            // Add colors to different clusters, depending on their similarity to the centroid.
			for (color in imageColors) {
				var smallestDistanceIndex = 0;
				var smallestDistance = Color.distanceBetween(color, clusters[0].centroid);
				for (j in 1...clusters.length) {
					var currentDistance = Color.distanceBetween(color, clusters[j].centroid);
					if (currentDistance < smallestDistance) {
						smallestDistance = currentDistance;
						smallestDistanceIndex = j;
					}
				}
				clusters[smallestDistanceIndex].items.push(color);
			}

            // Recalculate centroids, keeping old centroid if cluster is empty
            converged = true;
            for (cluster in clusters) {
                var oldCentroid = cluster.centroid;
                if (cluster.items.length > 0) {
                    cluster.centroid = Color.getAverage(cluster.items);
                }
                if (Color.distanceBetween(oldCentroid, cluster.centroid) > 0.01) converged = false;
            }
		}

		return clusters;
    }

	/**
		Returns up to amount random values. With distinct disabled, sampling allows repetitions. With distinct enabled, duplicate encounters can remove entries from the supplied array.
	**/
	public static function pickElementsAtRandom<T>(values:Array<T>, amount:Int, distinct:Bool = false):Array<T> {
		if (values.length == 0) return [];

		// Use floor to avoid index out of bounds (round can produce values.length)
		if (!distinct) return [for (i in 0...amount) values[Std.int(Math.random() * values.length)]];

		var result:Array<T> = [];
		while (result.length < amount && values.length != 0) {
			var sampleIndex = Std.int(Math.random() * values.length);
			var value = values[sampleIndex];
			if (result.contains(value)) {
				values.remove(value);
				continue;
			}
			result.push(value);
		}
		return result;
	}
}
