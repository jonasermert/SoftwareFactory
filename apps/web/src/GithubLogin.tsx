import { useEffect, useState } from "react";
import { api, Failure } from "./api";

const device = "https://github.com/login/device";
const messages: Record<string, string> = {
  "github-disabled": "This account is deactivated.",
  "github-legacy":
    "This profile already has a local account. Link it once in the terminal: access link-github NAME GITHUB_USER",
  "github-expired": "The code has expired. Please start again.",
  "github-denied": "GitHub sign-in was cancelled.",
  "github-client":
    "Check the GitHub client ID and enable device flow for the app.",
  "github-limited": "GitHub limit reached. Try again later.",
  "github-network": "GitHub is not reachable. Try again.",
};

export default function GithubLogin({ onLogin }: { onLogin: () => void }) {
  const [flow, start] = useState<{ flow: string; code: string }>(),
    [error, fail] = useState(""),
    [busy, wait] = useState(false),
    [first, delay] = useState(5);
  const text = (e: unknown) =>
    (e instanceof Failure && messages[e.message]) ||
    "GitHub sign-in failed. Please start again.";
  useEffect(() => {
    if (!flow) return;
    let stopped = false,
      timer: number;
    async function poll() {
      let next = 5;
      try {
        const result = await api("login", { action: "poll", flow: flow!.flow });
        if (stopped) return;
        if (!result.pending) {
          start(undefined);
          onLogin();
          return;
        }
        next = result.interval;
      } catch (e) {
        if (stopped) return;
        // Only an answer from the server ends the attempt.
        if (e instanceof Failure) {
          start(undefined);
          fail(text(e));
          return;
        }
      }
      timer = window.setTimeout(poll, next * 1000);
    }
    timer = window.setTimeout(poll, first * 1000);
    return () => {
      stopped = true;
      clearTimeout(timer);
    };
  }, [flow]);
  async function begin() {
    fail("");
    wait(true);
    try {
      const result = await api("login", { action: "begin" });
      delay(result.interval);
      start({ flow: result.flow, code: result.code });
    } catch (e) {
      fail(text(e));
    } finally {
      wait(false);
    }
  }
  return (
    <section className="card my-auto p-7 stack">
      <h1>Sign in</h1>
      {flow ? (
        <>
          <p>Enter this code on GitHub and confirm the access.</p>
          <code className="text-3xl select-all">{flow.code}</code>
          <a href={device} target="_blank" rel="noreferrer">
            Open GitHub
          </a>
          <button onClick={() => start(undefined)}>Cancel sign-in</button>
          <small role="status">Waiting for your confirmation …</small>
        </>
      ) : (
        <>
          <p>
            Use your own GitHub account. Your Flutter projects are loaded
            automatically.
          </p>
          <button disabled={busy} className="primary" onClick={begin}>
            Sign in with GitHub
          </button>
        </>
      )}
      {error && <p role="alert">{error}</p>}
    </section>
  );
}
