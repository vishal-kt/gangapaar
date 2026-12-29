# JsonLoader — Safe offline JSON file reader returning typed Dictionaries.
# Pure utility: zero autoload dependencies.
class_name JsonLoader
extends RefCounted


static func load_dictionary(res_path: String) -> Dictionary:
	if not FileAccess.file_exists(res_path):
		push_error("JsonLoader: file not found: %s" % res_path)
		return {}

	var file: FileAccess = FileAccess.open(res_path, FileAccess.READ)
	if file == null:
		push_error("JsonLoader: failed to open %s (error %d)" % [res_path, FileAccess.get_open_error()])
		return {}

	var raw_text: String = file.get_as_text()
	file.close()

	return parse_dictionary(raw_text, res_path)


static func parse_dictionary(raw_text: String, source_label: String = "<string>") -> Dictionary:
	var parser: JSON = JSON.new()
	var err: Error = parser.parse(raw_text)
	if err != OK:
		push_error(
			"JsonLoader: JSON parse error in %s at line %d: %s"
			% [source_label, parser.get_error_line(), parser.get_error_message()]
		)
		return {}

	if parser.data is Dictionary:
		return parser.data as Dictionary

	push_error("JsonLoader: expected top-level JSON object in %s" % source_label)
	return {}
