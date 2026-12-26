import { createRoot } from "react-dom/client";
import { lazy, Suspense } from "react";
import "./style.css";
const Page = lazy(() =>
  location.pathname === "/status" || location.hash === "#/status"
    ? import("./Status")
    : import("./Dashboard"),
);
createRoot(document.getElementById("root")!).render(
  <Suspense fallback="Software Factory …">
    <Page />
  </Suspense>,
);
