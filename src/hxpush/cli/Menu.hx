package hxpush.cli;

import hxpush.cli.Stop.Closed;

typedef Choice = {
	var label:String;
	var ?hint:String;
}

enum Key {
	Up;
	Down;
	First;
	Last;
	Enter;
	Back;
	Digit(n:Int);
	Interrupt;
	End;
	Other;
}

class Menu {
	static inline var ROWS = 16;
	static inline var OTHER_LINES = 8;

	public static function pick(title:String, choices:Array<Choice>, start = 0, back = "Back"):Int {
		if (start < 0 || start >= choices.length)
			start = 0;
		return Term.arrows() ? keyed(title, choices, start, back) : numbered(title, choices, back);
	}

	static function numbered(title:String, choices:Array<Choice>, back:String):Int {
		Sys.println('\n$title\n');
		for (i => choice in choices) {
			Sys.println('  ${StringTools.lpad(Std.string(i + 1), " ", 2)}  ${choice.label}');
			if (choice.hint != null && choice.hint != "")
				Sys.println(Commands.indent(Term.wrap(choice.hint, 70).join("\n"), "        "));
		}
		Sys.println('   0  $back');
		while (true) {
			var answer:Null<String> = Term.ask("Choose a number: ");
			if (answer == null)
				throw new Closed();
			var n:Null<Int> = ~/^\d{1,4}$/.match(answer) ? Std.parseInt(answer) : null;
			if (n != null && n <= choices.length)
				return n - 1;
			Sys.println('Type a number from 0 to ${choices.length}.');
		}
	}

	static function keyed(title:String, choices:Array<Choice>, start:Int, back:String):Int {
		var all:Array<Choice> = choices.concat([{label: back}]);
		var at = start;
		var drawn = 0;
		var width = Term.width() - 1;
		var rows = Std.int(Math.max(3, Math.min(ROWS, Term.height() - OTHER_LINES)));
		var result = -1;
		Sys.println('\n$title');
		Term.raw(() -> {
			while (result < 0) {
				drawn = draw(all, at, drawn, width, rows);
				switch Term.key() {
					case Up: at = (at + all.length - 1) % all.length;
					case Down: at = (at + 1) % all.length;
					case First: at = 0;
					case Last: at = all.length - 1;
					case Enter: result = at;
					case Back | Digit(0): result = all.length - 1;
					case Digit(n) if (choices.length <= 9 && n <= choices.length): result = n - 1;
					case Interrupt | End: throw new Closed();
					default:
				}
			}
		});
		Sys.print(erase(drawn));
		Sys.println(Term.cut('  > ${all[result].label}', width));
		return result == choices.length ? -1 : result;
	}

	static function erase(lines:Int):String
		return lines == 0 ? "" : '\x1b[${lines}A\r\x1b[J';

	static function draw(all:Array<Choice>, at:Int, drawn:Int, width:Int, rows:Int):Int {
		var from = all.length <= rows ? 0 : Std.int(Math.max(0, Math.min(at - (rows >> 1), all.length - rows)));
		var to = Std.int(Math.min(all.length, from + rows));
		var lines:Array<String> = [from > 0 ? '    ... $from more above' : ""];
		for (i in from...to)
			lines.push((i == at ? "  > " : "    ") + all[i].label);
		lines.push(to < all.length ? '    ... ${all.length - to} more below' : "");
		var hint:Null<String> = all[at].hint;
		if (hint != null && hint != "")
			for (line in Term.wrap(hint, width - 2))
				lines.push("  " + line);
		lines.push(width < 46 ? "  Enter select, q back" : "  Up/Down move, Enter select, Left or q back");
		Sys.print(erase(drawn) + [for (line in lines) Term.cut(line, width) + "\n"].join(""));
		Sys.stdout().flush();
		return lines.length;
	}
}
