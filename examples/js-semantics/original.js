// JS 语义陷阱原程序（Node，合成数据；CS-43 / IP-27）。
// 用法：node original.js <case>；输出一行 JSON：{"case":<name>,"result":<value>}（deterministic，无时间/随机/网络）。
// 每个用例对应一个 JS 与其它语言最容易产生分歧的语义点：
//   数值格式 / JSON 数值与键序 / 默认排序 / UTF-16 字符串 / 类型强制 / Math.round / + 隐式转换 / == / 字符串操作
const name = process.argv[2] ?? "";

const cases = {
  // 数字 → 字符串（ECMAScript Number::toString：最短往返表示 + 指数阈值 1e21 / 1e-7）
  "float-format": () => [
    String(0.1 + 0.2),
    String(1 / 3),
    String(1e21),
    String(1e20),
    String(1e-7),
    String(1e-6),
    String(-0),
    String(2.0),
    String(123456789.123456789),
    String(Number.MAX_VALUE),
    String(5e-324),
  ],
  // JSON.stringify 把非有限数写成 null、-0 写成 0
  "json-numbers": () => ({
    nan: NaN,
    inf: Infinity,
    ninf: -Infinity,
    negzero: -0,
    big: 1e21,
    frac: 0.1 + 0.2,
  }),
  // 整数形索引键（"0"…"4294967294" 且无前导零）按数值升序排在前，其余键保持插入序
  "json-key-order": () => ({
    direct: JSON.parse(
      JSON.stringify({ b: 1, 2: 2, a: 3, 1: 4, 10: 5, "01": 6 })
    ),
    parsed: JSON.parse('{"1":1,"a":2,"0":3}'),
  }),
  // Array.prototype.sort 缺省按字符串（UTF-16 码元）比较，不是数值比较
  "array-sort": () => ({
    def: [10, 9, 1, 2, 100].sort(),
    strs: ["b", "a", "B", "A", "😀", "z"].sort(),
    num: [10, 9, 1, 2, 100].sort((a, b) => a - b),
  }),
  // 字符串是 UTF-16 码元序列：.length 计码元，codePointAt 还原码点，展开按码点计数
  "utf16-string": () => {
    const s = "😀";
    const t = "a😀b";
    return {
      len: s.length,
      cp: s.codePointAt(0),
      hi: s.charCodeAt(0),
      lo: s.charCodeAt(1),
      spread: [...s].length,
      slice: t.slice(1, 3),
      idx: t[1] + t[2],
    };
  },
  // String → Number / parseInt / 隐式算术转换的边界
  "number-coercion": () => ({
    hex: Number(" 0x10 "),
    empty: Number(""),
    exp: Number("1e3"),
    junk: Number("12abc"),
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
  // Math.round 向 +∞ 取半（-2.5 → -2，-0.5 → -0）；Math.max() 无参为 -Infinity
  "math-round": () => ({
    neg: Math.round(-0.5),
    half: Math.round(0.5),
    twohalf: Math.round(2.5),
    negtwohalf: Math.round(-2.5),
    onehalf: Math.round(1.5),
    max: Math.max(),
    min: Math.min(),
    floor: Math.floor(-0.5),
    ceil: Math.ceil(-0.5),
    modneg: -7 % 3,
    modneg2: 7 % -3,
  }),
  // ToPrimitive / ToString 的隐式转换（数组按 join，普通对象是 [object Object]）
  "js-coercion": () => {
    const o = {};
    return {
      arr: [1, 2] + [3, 4],
      obj: o + "",
      empty: [] + {},
      both: [] + [],
      nullArr: [null] + "",
      undefArr: [undefined] + "",
      sNull: String(null),
      sNegZero: String(-0),
      sArr: String([null]),
      sObj: String(o),
    };
  },
  // 抽象相等（==）与严格相等（===）的差别；[] == ![] 为 true
  "equality": () => ({
    looseStr: 0 == "0",
    strictStr: 0 === "0",
    nullUndef: null == undefined,
    nullUndefStrict: null === undefined,
    nan: NaN === NaN,
    arrNum: [1] == 1,
    emptyZero: "" == 0,
    arrNotArr: [] == ![],
  }),
  // 字符串 API 的边界：负索引切片、全大写展开（ß → SS）、trim、split、padStart
  "string-ops": () => ({
    sliceNeg: "abcdef".slice(1, -1),
    upper: "ß".toUpperCase(),
    trim: " \t x \n".trim(),
    split: "a,,b".split(","),
    pad: "7".padStart(3, "0"),
  }),
};

let result;
if (Object.prototype.hasOwnProperty.call(cases, name)) {
  result = cases[name]();
} else {
  result = { error: "unknown-case", case: name };
}
process.stdout.write(JSON.stringify({ case: name, result }) + "\n");
process.exit(0);
