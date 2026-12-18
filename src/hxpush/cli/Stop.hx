package hxpush.cli;

class Stop extends haxe.Exception {}

class Closed extends haxe.Exception {
	public function new()
		super("There is no more input.");
}
