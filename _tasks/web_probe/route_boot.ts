// PF-107 测量页的联机入口：连本机试玩服 play_server.mjs，走正式的房间切图流程。只认回环地址，不进任何正式产物。
import { GodotTransport } from "../../../服务端/xiuxian-server/src/client/godot_transport.ts";
import { joinOptions } from "../../../服务端/xiuxian-server/src/shared/identity.ts";

const query = new URLSearchParams(location.search);
// 测试宿主只放行一个来源，房间连接也走页面这个端口，由 route_probe.py 转给试玩服。
if (location.hostname === "127.0.0.1" && query.has("seat")) {
  const transport = new GodotTransport({ endpoint: location.origin, join: { ...joinOptions(), debugPlayer: query.get("seat") } });
  Object.assign(window, { XiuxianTransport: transport });
  window.addEventListener("pagehide", () => transport.leave());
}
