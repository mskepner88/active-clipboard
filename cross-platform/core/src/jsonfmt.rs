use serde_json::{Map, Value};

/// Foundation `JSONSerialization` with `.sortedKeys`, and `.prettyPrinted` when asked.
/// Pretty output uses two-space indents and a space on each side of the colon.
pub fn foundation_json(text: &str, pretty: bool) -> Option<String> {
    let value: Value = serde_json::from_str(text.trim()).ok()?;
    let mut out = String::new();
    write_value(&value, pretty, 0, &mut out);
    Some(out)
}

fn write_value(value: &Value, pretty: bool, indent: usize, out: &mut String) {
    match value {
        Value::Null => out.push_str("null"),
        Value::Bool(flag) => out.push_str(if *flag { "true" } else { "false" }),
        Value::Number(number) => out.push_str(&number.to_string()),
        Value::String(text) => {
            out.push_str(&serde_json::to_string(text).unwrap_or_else(|_| "\"\"".into()))
        }
        Value::Array(items) => write_array(items, pretty, indent, out),
        Value::Object(map) => write_object(map, pretty, indent, out),
    }
}

fn write_array(items: &[Value], pretty: bool, indent: usize, out: &mut String) {
    if items.is_empty() {
        out.push_str("[]");
        return;
    }
    if !pretty {
        out.push('[');
        for (index, item) in items.iter().enumerate() {
            if index > 0 {
                out.push(',');
            }
            write_value(item, false, 0, out);
        }
        out.push(']');
        return;
    }
    out.push_str("[\n");
    for (index, item) in items.iter().enumerate() {
        if index > 0 {
            out.push_str(",\n");
        }
        push_indent(out, indent + 1);
        write_value(item, true, indent + 1, out);
    }
    out.push('\n');
    push_indent(out, indent);
    out.push(']');
}

fn write_object(map: &Map<String, Value>, pretty: bool, indent: usize, out: &mut String) {
    let mut keys: Vec<&String> = map.keys().collect();
    keys.sort();
    if keys.is_empty() {
        out.push_str("{}");
        return;
    }
    if !pretty {
        out.push('{');
        for (index, key) in keys.iter().enumerate() {
            if index > 0 {
                out.push(',');
            }
            out.push_str(&serde_json::to_string(key).unwrap_or_else(|_| "\"\"".into()));
            out.push(':');
            write_value(&map[*key], false, 0, out);
        }
        out.push('}');
        return;
    }
    out.push_str("{\n");
    for (index, key) in keys.iter().enumerate() {
        if index > 0 {
            out.push_str(",\n");
        }
        push_indent(out, indent + 1);
        out.push_str(&serde_json::to_string(key).unwrap_or_else(|_| "\"\"".into()));
        out.push_str(" : ");
        write_value(&map[*key], true, indent + 1, out);
    }
    out.push('\n');
    push_indent(out, indent);
    out.push('}');
}

fn push_indent(out: &mut String, level: usize) {
    for _ in 0..level {
        out.push_str("  ");
    }
}
