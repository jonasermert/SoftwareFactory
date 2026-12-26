export type Row = Record<string, any>;
export interface Project extends Row {
  key: string;
  repository: string;
  name: string;
  type: string;
}
export interface Snapshot extends Row {
  projects: Project[];
  agents: Row[];
  tasks: Row[];
  milestones?: Row[];
  views?: Row[];
  runs: Row[];
  user: {
    name: string;
    display: string;
    github?: string;
    role: "admin" | "viewer" | "operator" | "developer";
    sid: number;
  };
}
type Endpoint =
  | "snapshot"
  | "login"
  | "account"
  | "tasks"
  | "status"
  | "github"
  | "analytics"
  | "knowledge"
  | "overview"
  | "monitor"
  | "checks"
  | "pilots";
export class Failure extends Error {
  code: number;
  readonly localTools?: boolean;
  readonly github: boolean;
  constructor(
    code: number,
    message: string,
    localTools?: boolean,
    github = false,
  ) {
    super(message);
    this.code = code;
    this.localTools = localTools;
    this.github = github;
  }
}
let sid = "",
  tag = "";
export async function api<T extends Row = Row>(
  path: Endpoint,
  body?: Row,
): Promise<T> {
  const headers: Record<string, string> = {};
  if (sid && path !== "login" && path !== "status")
    headers["X-Factory-Session"] = sid;
  if (body) headers["Content-Type"] = "application/json";
  if (path === "snapshot" && tag) headers["If-None-Match"] = tag;
  const response = await fetch("/api/" + path, {
    method: body ? "POST" : "GET",
    headers,
    body: JSON.stringify(body),
    cache: "no-store",
    signal: AbortSignal.timeout(12000),
  });
  if (response.status === 304) throw new Failure(304, "Unchanged");
  const data = await response.json().catch(() => null);
  if (data?.signedOut || (response.status === 401 && sid && path !== "login")) {
    location.reload();
    throw new Failure(401, "Session closed");
  }
  if (
    !response.ok ||
    !data ||
    (data.error && !(path === "checks" && data.error === "storage"))
  )
    throw new Failure(
      response.status,
      response.status === 409
        ? "Changes in status. Please check again."
        : data?.error || "Request failed (" + response.status + ")",
      path === "snapshot" && typeof data?.localTools === "boolean" ? data.localTools : undefined,
      data?.signIn === "github",
    );
  if (
    path === "status" &&
    (!data.at || !data.components || !Array.isArray(data.incidents))
  )
    throw Error("Invalid status");
  if (path === "login" && data.sid) sid = String(data.sid);
  if (path === "snapshot" || path === "tasks") {
    if (
      !data.user?.sid ||
      !["tasks", "projects", "agents", "runs"].every((k) =>
        Array.isArray(data[k]),
      )
    )
      throw Error("Invalid data status");
    sid = String(data.user.sid);
    tag = response.headers.get("ETag") || "";
  }
  return data;
}
export function safe(url: string) {
  return /^https:\/\/github\.com\/[a-zA-Z0-9][a-zA-Z0-9_-]{0,38}\/[\w.-]+\/(?:(?:pull|issues)\/\d+|commit\/[a-f0-9]{40}|blob\/(?:main|[a-f0-9]{40})\/[\w.\/-]+#L\d+-L\d+)$/.test(
    url,
  ) && !url.includes("/../")
    ? url
    : undefined;
}
export function download(name: string, data: unknown) {
  const a = document.createElement("a");
  a.href = URL.createObjectURL(
    new Blob(
      [typeof data === "string" ? data : JSON.stringify(data, null, 2)],
      {
        type: name.endsWith("csv")
          ? "text/csv;charset=utf-8"
          : "application/json",
      },
    ),
  );
  a.download = name;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 30000);
}
