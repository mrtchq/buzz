import buzzMark from "@/assets/invite/mark.png";
import "@/features/invite/ui/invite-page.css";
import { openLinkFromUrl } from "@/features/open/open-link";
import {
  BUZZ_RELEASES_URL,
  detectBuzzOperatingSystem,
  resolveBuzzDownloadUrl,
} from "@/shared/lib/buzz-download";
import { Button } from "@/shared/ui/button";
import * as React from "react";

/**
 * Desktop browsers ignore a scheme no app handles. Mobile browsers show an
 * error for one, so elsewhere the page waits for a tap.
 */
const OPENS_ON_LOAD = new Set(["macos", "windows", "linux"]);

/** Landing page for `/open/<rest>`: hands `buzz://<rest>` to the app. */
export function OpenLinkPage() {
  const openLink = openLinkFromUrl(
    window.location.pathname,
    window.location.search,
  );
  const [operatingSystem] = React.useState(() =>
    detectBuzzOperatingSystem(navigator),
  );
  const opensOnLoad = OPENS_ON_LOAD.has(operatingSystem);
  const computerOnly =
    openLink !== null &&
    !openLink.opensInMobileApp &&
    (operatingSystem === "ios" || operatingSystem === "android");
  const link = computerOnly ? null : (openLink?.href ?? null);
  const launched = React.useRef(false);
  const [downloadUrl, setDownloadUrl] = React.useState(BUZZ_RELEASES_URL);

  React.useEffect(() => {
    if (!link || !opensOnLoad || launched.current) return;
    launched.current = true;
    window.location.href = link;
  }, [link, opensOnLoad]);

  React.useEffect(() => {
    if (!link) return;
    let active = true;
    resolveBuzzDownloadUrl().then((url) => {
      if (active) setDownloadUrl(url);
    });
    return () => {
      active = false;
    };
  }, [link]);

  return (
    <div className="invite-page">
      <img className="invite-mark" src={buzzMark} alt="Skillborn" />
      <div className="invite-stack">
        <div className="invite-card">
          {link ? (
            <>
              <h1>{opensOnLoad ? "Opening Skillborn…" : "Open in Skillborn"}</h1>
              <p className="invite-intro">
                {opensOnLoad
                  ? "If Skillborn doesn't open, use the button below."
                  : "Tap the button below to open this link in Skillborn."}
              </p>
              <div className="invite-actions">
                <Button
                  asChild
                  className="h-10 w-full bg-black text-white hover:bg-black/90 focus-visible:ring-black"
                >
                  <a href={link}>Open in Skillborn</a>
                </Button>
              </div>
            </>
          ) : openLink ? (
            <>
              <h1>Open this link on a computer</h1>
              <p className="invite-intro">
                The mobile app can&apos;t open this link yet. Open it in
                Skillborn on your computer.
              </p>
            </>
          ) : (
            <>
              <h1>This link doesn&apos;t work</h1>
              <p className="invite-intro">
                Skillborn can&apos;t open this address. Check the link and try again.
              </p>
            </>
          )}
        </div>
        {link ? (
          <p className="invite-download">
            Don&apos;t have the app?{" "}
            <a
              className="ml-1 font-medium text-black underline-offset-4 hover:text-black/70 hover:underline focus-visible:underline"
              href={downloadUrl}
              rel="noreferrer"
              target="_blank"
            >
              Download the app
            </a>
          </p>
        ) : null}
      </div>
    </div>
  );
}
