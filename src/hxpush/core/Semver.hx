package hxpush.core;

enum BumpKind {
	Major;
	Minor;
	Patch;
}

/**
	Minimal semantic version: MAJOR.MINOR.PATCH with optional -prerelease.
	Build metadata (+x) is accepted when parsing and dropped.
**/
class Semver {
	static var re = ~/^(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.\-]+))?(?:\+[0-9A-Za-z.\-]+)?$/;

	public final major:Int;
	public final minor:Int;
	public final patch:Int;
	public final pre:Null<String>;

	public function new(major:Int, minor:Int, patch:Int, ?pre:String) {
		this.major = major;
		this.minor = minor;
		this.patch = patch;
		this.pre = pre;
	}

	public static function parse(s:String):Null<Semver> {
		if (!re.match(StringTools.trim(s)))
			return null;
		return new Semver(Std.parseInt(re.matched(1)), Std.parseInt(re.matched(2)), Std.parseInt(re.matched(3)), re.matched(4));
	}

	/** A bump always drops the prerelease tag. **/
	public function bump(kind:BumpKind):Semver {
		return switch kind {
			case Major: new Semver(major + 1, 0, 0);
			case Minor: new Semver(major, minor + 1, 0);
			case Patch: new Semver(major, minor, patch + 1);
		}
	}

	public function compare(other:Semver):Int {
		if (major != other.major)
			return major - other.major;
		if (minor != other.minor)
			return minor - other.minor;
		if (patch != other.patch)
			return patch - other.patch;
		if (pre == other.pre)
			return 0;
		if (pre == null)
			return 1;
		if (other.pre == null)
			return -1;
		return Reflect.compare(pre, other.pre);
	}

	public function toString():String {
		return '$major.$minor.$patch' + (pre != null ? '-$pre' : "");
	}
}
