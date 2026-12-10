///|
fn print_usage() -> Unit {
  println("Usage: c4-excalidraw <input-file> [options]")
  println("")
  println("Options:")
  println(
    "  -o, --out <dir>          Output directory (default: current directory)",
  )
  println("  --view <id>              Render only the specified view ID")
  println(
    "  --format <fmt>           Input format: auto | likec4 | structurizr (default: auto)",
  )
  println("  -h, --help               Show this help message")
}

///|
fn sanitize_filename(name : String) -> String {
  let buf = StringBuilder()
  for c in name {
    if (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '-' ||
      c == '_' {
      buf.write_char(c)
    } else {
      buf.write_char('_')
    }
  }
  let res = buf.to_string()
  if res.is_empty() {
    "diagram"
  } else {
    res
  }
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    print_usage()
    return
  }
  let mut input_path = ""
  let mut out_dir = "."
  let mut view_filter : String? = None
  let mut format : @lib.InputFormat = Auto
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    if arg == "-h" || arg == "--help" {
      print_usage()
      return
    } else if (arg == "-o" || arg == "--out") && i + 1 < args.length() {
      out_dir = args[i + 1]
      i += 2
    } else if arg == "--view" && i + 1 < args.length() {
      view_filter = Some(args[i + 1])
      i += 2
    } else if arg == "--format" && i + 1 < args.length() {
      match args[i + 1] {
        "likec4" => format = LikeC4
        "structurizr" => format = Structurizr
        _ => format = Auto
      }
      i += 2
    } else if input_path.is_empty() {
      input_path = arg
      i += 1
    } else {
      i += 1
    }
  }
  if input_path.is_empty() {
    println("Error: input file is required")
    print_usage()
    return
  }
  let source = @fs.read_file_to_string(input_path) catch {
    _ => {
      println("Error reading file: '\{input_path}'")
      return
    }
  }
  match @lib.convert(source, format~, filename=input_path, view_filter~) {
    Err(msg) => println("Error: \{msg}")
    Ok(outputs) => {
      if out_dir != "." && !@fs.path_exists(out_dir) {
        @fs.create_dir(out_dir) catch {
          _ => {
            println("Error creating output directory: '\{out_dir}'")
            return
          }
        }
      }
      for out in outputs {
        let fname = sanitize_filename(out.view_id)
        let out_path = "\{out_dir}/\{fname}.excalidraw"
        @fs.write_string_to_file(out_path, out.excalidraw_json) catch {
          _ => {
            println("Error writing file: '\{out_path}'")
            return
          }
        }
        println("Generated: \{out_path}")
      }
    }
  }
}
