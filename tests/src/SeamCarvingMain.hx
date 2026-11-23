package;

import utest.Runner;
import tests.SeamCarvingTest;

/**
	Runs the seam-carving suite in isolation.
**/
class SeamCarvingMain {
	/**
		Registers the seam-carving tests with the normal reporter and starts the runner.
	**/
	static function main() {
		var runner = new Runner();
		runner.addCase(new SeamCarvingTest());
		new PrettyReporter(runner);
		runner.run();
	}
}
