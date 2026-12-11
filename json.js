// JSON for .rune/tasks.json. The JS runtime has JSON built in; this wraps it with the
// error style the board expects and keeps the file pretty-printed.

const json = {};

json.encode = function encode(value) {
  return JSON.stringify(value, null, 2);
};

json.decode = function decode(text) {
  if (typeof text !== "string") {
    return [null, "not a string"];
  }
  let body = text;
  if (body.charCodeAt(0) === 0xfeff) {
    body = body.slice(1);
  }
  try {
    return [JSON.parse(body), null];
  } catch (e) {
    return [null, e && e.message ? e.message : String(e)];
  }
};

module.exports = json;
