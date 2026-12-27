import { answer } from "./ai-organization-chat/index.ts";
import { validate } from "./ai-import-excel/index.ts";
function check(ok: boolean) {
  if (!ok) throw Error("Unexpected result");
}
Deno.test("Vietnamese filters and resources", () => {
  const fields = ["participants", "location", "preparation_unit"].map(
    (field_key) => ({ field_key, field_type: "text", validation_rules: {} }),
  );
  const all = [...fields, {
    field_key: "room",
    field_type: "reference",
    validation_rules: { count_key: "n" },
  }];
  const rows = [{
    event_date: "2026-05-04",
    start_time: "08:00",
    end_time: "09:00",
    content: "Họp tổ",
    custom_fields: {
      participants: "Trường",
      location: "PH2",
      preparation_unit: "VHXH",
      n: 65,
    },
    resource_snapshot: { room: { id: "a", capacity: 60 } },
  }];
  const ask = (q: string) =>
    answer(
      q,
      "2026-05-04",
      all,
      rows,
      [{ id: "a", is_active: true, code: "F101" }],
      {},
      false,
      new Date("2026-05-04"),
    );
  for (
    const q of [
      "Hôm nay cơ quan có những cuộc họp nào?",
      "Tuần này anh Trường tham gia cuộc họp nào?",
      "Có bao nhiêu cuộc họp tại PH2?",
      "Tổng hợp công việc do VHXH chuẩn bị",
      "Lớp nào vượt sức chứa phòng?",
    ]
  ) check(ask(q).includes("Họp tổ"));
  check(ask("F101 còn trống từ 8h đến 10h thứ Hai không?").includes("Đã đặt"));
  check(ask("F101 còn trống từ 9h đến 10h thứ Hai không?").includes("Trống"));
  check(!ask("Có bao nhiêu cuộc họp tại PH3?").includes("Họp tổ"));
});
Deno.test("Reject malformed model response", () => {
  let failed = false;
  try {
    validate(
      [{ source: 1, values: { time: "25:70" }, unclear: [], warnings: [] }],
      [{ field_key: "time", field_type: "time" }],
      [1],
    );
  } catch {
    failed = true;
  }
  check(failed);
});
import { checkedColumns } from "./ai-import-excel/index.ts";
Deno.test("Template AI preserves Excel labels and rejects invented bindings", () => {
  const columns = [{
    index: 0,
    label: "Title",
    binding: "content",
    type: "textarea",
  }];
  if (
    checkedColumns({ columns }, ["Chuyên đề"]).columns[0].label !== "Chuyên đề"
  ) throw Error("label");
  if (checkedColumns({ columns }).columns[0].label !== "Title") {
    throw Error("pdf");
  }
  columns[0].binding = "id";
  try {
    checkedColumns({ columns });
  } catch {
    return;
  }
  throw Error("Untrusted binding");
});
