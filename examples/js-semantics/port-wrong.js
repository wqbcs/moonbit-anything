// 反例端口（Node，合成数据）：故意在 4 个 JS 语义陷阱上"想当然"地实现错，
// 用来证明陷阱套件真的能抓住跨语言分歧（CS-43 / IP-27）。
// 错误点：
//   json-key-order：保持插入序，不按整数形索引键升序重排（直接拼 JSON 文本，避免 JSON.parse 归一化）
//   array-sort：缺省排序按数值 + localeCompare，而不是 UTF-16 码元字典序
//   utf16-string：把 UTF-16 码元当码点（length=1、charCodeAt 用码点）
//   string-ops：ß 不做全大写展开（像 MoonBit 的 to_upper 那样原样保留）
// 其余用例与 original.js 一致（对照组）。
const name = process.argv[2] ?? "";

function obj(fields) {
  // 故意：不重排整数形键，直接按传入顺序输出
  return (
    "{" +
    fields.map(([k, v]) => JSON.stringify(k) + ":" + v).join(",") +
    "}"
  );
}

const cases = {
  "float-format": () =>
    JSON.stringify([
      "0.30000000000000004",
      "0.3333333333333333",
      "1e+21",
      "100000000000000000000",
      "1e-7",
      "0.000001",
      "0",
      "2",
      "123456789.12345679",
      "1.7976931348623157e+308",
      "5e-324",
    ]),
  "json-numbers": () =>
    JSON.stringify({
      nan: null,
      inf: null,
      ninf: null,
      negzero: 0,
      big: 1e21,
      frac: 0.30000000000000004,
    }),
  // 错误 1：不按 JS 键序重排
  "json-key-order": () =>
    obj([
      [
        "direct",
        obj([
          ["b", "1"],
          ["2", "2"],
          ["a", "3"],
          ["1", "4"],
          ["10", "5"],
          ["01", "6"],
        ]),
      ],
      [
        "parsed",
        obj([
          ["1", "1"],
          ["a", "2"],
          ["0", "3"],
        ]),
      ],
    ]),
  // 错误 2：缺省排序按数值 / localeCompare
  "array-sort": () =>
    JSON.stringify({
      def: [10, 9, 1, 2, 100].sort((a, b) => a - b),
      strs: ["b", "a", "B", "A", "😀", "z"].sort((a, b) => a.localeCompare(b)),
      num: [10, 9, 1, 2, 100].sort((a, b) => a - b),
    }),
  // 错误 3：UTF-16 码元当成码点
  "utf16-string": () =>
    JSON.stringify({
      len: [..."😀"].length,
      cp: "😀".codePointAt(0),
      hi: 128512,
      lo: 0,
      spread: [..."😀"].length,
      slice: "😀",
      idx: "😀",
    }),
  "number-coercion": () =>
    JSON.stringify({
      hex: Number(" 0x10 "),
      empty: Number(""),
      exp: Number("1e3"),
      junk: null,
      ws: Number(" 42 "),
      p08: parseInt("08"),
      phex: parseInt("0x1f"),
      pneg: parseInt("  -12px"),
      unary: +"3.5",
      nulladd: null + 1,
      booladd: true + true,
      sub: "5" - 2,
      concat: "5" + 2,
    }),
  "math-round": () =>
    JSON.stringify({
      neg: Math.round(-0.5),
      half: Math.round(0.5),
      twohalf: Math.round(2.5),
      negtwohalf: Math.round(-2.5),
      onehalf: Math.round(1.5),
      max: null,
      min: null,
      floor: Math.floor(-0.5),
      ceil: Math.ceil(-0.5),
      modneg: -7 % 3,
      modneg2: 7 % -3,
    }),
  "js-coercion": () =>
    JSON.stringify({
      arr: "1,23,4",
      obj: "[object Object]",
      empty: "[object Object]",
      both: "",
      nullArr: "",
      undefArr: "",
      sNull: "null",
      sNegZero: "0",
      sArr: "",
      sObj: "[object Object]",
    }),
  "equality": () =>
    JSON.stringify({
      looseStr: true,
      strictStr: false,
      nullUndef: true,
      nullUndefStrict: false,
      nan: false,
      arrNum: true,
      emptyZero: true,
      arrNotArr: true,
    }),
  // 错误 4：ß 不做全大写展开
  "string-ops": () =>
    JSON.stringify({
      sliceNeg: "bcde",
      upper: "ß",
      trim: "x",
      split: ["a", "", "b"],
      pad: "007",
    }),
};

let fragment;
if (Object.prototype.hasOwnProperty.call(cases, name)) {
  fragment = cases[name]();
} else {
  fragment = JSON.stringify({ error: "unknown-case", case: name });
}
process.stdout.write(
  '{"case":' + JSON.stringify(name) + ',"result":' + fragment + "}\n"
);
process.exit(0);
