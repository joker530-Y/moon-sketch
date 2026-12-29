import * as g from "./gateway.mjs";
import sample from "./sample.mjs";
const $ = (id) => document.getElementById(id);
const pages = [...document.querySelectorAll("section")],
  refs = [
    "QUARTERLY.md",
    "examples/gateway/README.md",
    "cmd/demo/main.mbt",
    "experiments/robust/results.md",
    "experiments/isolated/README.md",
    "RELEASE.md",
  ];
pages.forEach((p, i) =>
  p.insertAdjacentHTML(
    "beforeend",
    "<footer><span>moon-sketch　 /　0" +
      (i + 1) +
      '　　<a href="https://github.com/joker530-Y/moon-sketch/blob/main/' +
      refs[i] +
      '">' +
      refs[i] +
      "</a></span></footer>",
  ),
);
const ids = ["intro", "gateway", "merge", "p90", "performance", "install"];
let at = 0;
function render() {
  at = Math.max(0, ids.indexOf(location.hash.slice(1)));
  pages.forEach((p, k) => p.classList.toggle("on", k === at));
  $("prev").disabled = !at;
  $("next").disabled = at === pages.length - 1;
  window.scrollTo(0, 0);
}
function go(i) {
  location.hash = ids[Math.min(ids.length - 1, Math.max(0, i))];
}
window.addEventListener("hashchange", render);
$("prev").onclick = () => go(at - 1);
$("next").onclick = () => go(at + 1);
window.onkeydown = (e) => {
  if (e.key === "ArrowRight") go(at + 1);
  if (e.key === "ArrowLeft") go(at - 1);
  if (e.key === "Home") go(0);
  if (e.key === "End") go(5);
};
window.onresize = () =>
  (document.querySelector("main").style.transform =
    "scale(" + Math.min(innerWidth / 1280, innerHeight / 720) + ")");
window.onresize();
render();
for (let i = 0; i < 25; i++) {
  let y = 145 + Math.sin((i / 24) * 3.14) * 118;
  $("art").innerHTML +=
    '<path fill="none" stroke="' +
    (i === 9 ? "#ffb25c" : "#68dec6") +
    '" opacity="' +
    (i === 9 ? 1 : 0.32 + i / 46) +
    '" stroke-width="2.5" d="M5 ' +
    (60 + i * 12) +
    " C 175 " +
    i * 18 +
    " 172 " +
    (445 - i * 12) +
    " 272 " +
    y +
    " S355 " +
    (9 + i * 6) +
    " 441 " +
    (144 + i * 5) +
    '"/>';
}
let k = 1;
function show(n) {
  k = n;
  const w = g.new_window();
  $("events").innerHTML = sample
    .map((r, j) => {
      if (j < n) g.observe(w, r.route, r.visitor, r.status, r.ms);
      return (
        '<tr style="opacity:' +
        (j < n ? 1 : 0.35) +
        '" class="' +
        (j === n - 1 ? "active" : "") +
        '"><td>' +
        r.route +
        "</td><td>" +
        r.visitor +
        "</td><td>" +
        r.status +
        "</td><td>" +
        r.ms +
        "</td></tr>"
      );
    })
    .join("");
  const v = JSON.parse(g.report(w));
  $("num").textContent = "已处理 " + v.requests + " / 4 条";
  $("p99").textContent = n ? v.p99Ms.toFixed(1) : "—";
  $("p95").textContent = n ? v.p95Ms.toFixed(1) : "—";
  $("uv").textContent = n ? v.estimatedVisitors.toFixed(2) : "—";
  $("slow").textContent = n ? v.serverErrors + " / " + v.over250ms : "—";
  $("route").textContent = n
    ? v.topRoutes[0].route + " × " + v.topRoutes[0].estimatedRequests
    : "—";
  $("step").disabled = n === 4;
}
$("step").onclick = () => show(k + 1);
$("reset").onclick = () => show(0);
$("all").onclick = () => show(4);
show(k);
$("run").onclick = () => {
  $("run").disabled = true;
  $("old").textContent = $("fresh").textContent = "…";
  $("msg").textContent = "正在加载两个发布包…";
  const start = performance.now();
  let worker;
  function done(message) {
    worker?.terminate();
    $("msg").textContent = message;
    $("run").disabled = false;
  }
  function fail() {
    $("old").textContent = $("fresh").textContent = "—";
    done("计算失败，请检查网络后重试。图中为历史结果。");
  }
  try {
    worker = new Worker(new URL("./worker.mjs", import.meta.url), {
      type: "module",
    });
    worker.onmessage = ({ data }) => {
      if (data.count) {
        $("msg").textContent = "已写入 " + data.count / 10000 + " / 200 万条";
        return;
      }
      const [old, fresh] = data.values;
      $("old").textContent = old;
      $("fresh").textContent = fresh;
      const error = (v) => Math.abs(Number(v) - 10.8999991).toFixed(5);
      const ms = Math.round(performance.now() - start);
      done(`两版各 100 万条，共 ${ms} ms（含加载） · 绝对误差约 ${error(old)} → ${error(fresh)}`);
    };
    worker.onerror = worker.onmessageerror = fail;
  } catch {
    fail();
  }
};
