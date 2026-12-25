// 故意留一个无类型注解的导出，用来演示 UNTYPED.md
export const greet = (name) => `hi ${name}`;

export function slugify(input: string): string {
  return input.trim().toLowerCase();
}
