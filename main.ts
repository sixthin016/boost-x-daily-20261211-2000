// Boost X entry checker.
//
// Reads POSTS.json (the list of X post addresses entered for this
// bounty), validates every address, and prints the canonical list as
// JSON. The house scores the posts themselves; this program only makes
// sure the hand-in is well formed: at most four posts, all from one
// account, each a real X status address, no duplicates.
//
//   node main.ts [--in <path>] [--strict] [--help]
//
// Without --in it reads the POSTS.json sitting next to this file, so a
// bare run works from any working directory. Standard library only, no
// network, no clock: the same input always prints the same bytes.

import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const HOSTS = new Set([
  "x.com",
  "www.x.com",
  "mobile.x.com",
  "twitter.com",
  "www.twitter.com",
  "mobile.twitter.com",
]);

const HANDLE_RE = /^[A-Za-z0-9_]{1,15}$/;
const ID_RE = /^\d{15,}$/;
const MAX_POSTS = 4;

function fail(message: string): never {
  console.error(`error: ${message}`);
  process.exit(1);
}

function usage(): string {
  return [
    "usage: node main.ts [--in <path>] [--strict] [--help]",
    "",
    "Validate POSTS.json and print the canonical post list as JSON.",
    "  --in <path>  read this file instead of ./POSTS.json beside main.ts",
    "  --strict     an empty post list is an error",
    "  --help       print this text",
  ].join("\n");
}

interface Options {
  inputPath: string;
  strict: boolean;
}

function parseArgs(argv: string[]): Options {
  let inputPath = fileURLToPath(new URL("./POSTS.json", import.meta.url));
  let strict = false;
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--help" || arg === "-h") {
      console.log(usage());
      process.exit(0);
    } else if (arg === "--strict") {
      strict = true;
    } else if (arg === "--in") {
      const next = argv[++i];
      if (next === undefined) fail("--in needs a path");
      inputPath = next;
    } else {
      fail(`unknown argument: ${arg}`);
    }
  }
  return { inputPath, strict };
}

interface PostRef {
  handle: string | null; // null for the /i/web/status/<id> shape
  id: string;
}

function parsePost(raw: unknown, index: number): PostRef {
  if (typeof raw !== "string") {
    fail(`posts[${index}] is not a string`);
  }
  let url: URL;
  try {
    url = new URL(raw);
  } catch {
    fail(`posts[${index}] is not a URL: ${raw}`);
  }
  if (!HOSTS.has(url.hostname.toLowerCase())) {
    fail(`posts[${index}] is not an X address: ${raw}`);
  }
  // Query and fragment carry no identity; url.pathname already drops them.
  const parts = url.pathname.split("/").filter((p) => p !== "");
  if (parts.length === 4 && parts[0] === "i" && parts[1] === "web" && parts[2] === "status") {
    if (!ID_RE.test(parts[3])) fail(`posts[${index}] has a bad status id: ${raw}`);
    return { handle: null, id: parts[3] };
  }
  if (parts.length === 3 && parts[1] === "status") {
    if (!HANDLE_RE.test(parts[0])) fail(`posts[${index}] has a bad handle: ${raw}`);
    if (!ID_RE.test(parts[2])) fail(`posts[${index}] has a bad status id: ${raw}`);
    return { handle: parts[0], id: parts[2] };
  }
  fail(`posts[${index}] is not a status address: ${raw}`);
}

function main(): void {
  const { inputPath, strict } = parseArgs(process.argv.slice(2));

  let text: string;
  try {
    text = readFileSync(inputPath, "utf8");
  } catch {
    fail(`cannot read ${inputPath}`);
  }
  let data: unknown;
  try {
    data = JSON.parse(text);
  } catch {
    fail(`${inputPath} is not valid JSON`);
  }
  if (typeof data !== "object" || data === null || Array.isArray(data)) {
    fail('root must be an object like {"posts": [...]}');
  }
  const posts = (data as Record<string, unknown>).posts;
  if (!Array.isArray(posts)) {
    fail('root must carry a "posts" array');
  }
  if (posts.length > MAX_POSTS) {
    fail(`at most ${MAX_POSTS} posts may be entered, got ${posts.length}`);
  }
  if (posts.length === 0) {
    if (strict) fail("the post list is empty");
    console.error("warning: the post list is empty");
  } else if (posts.length === 1) {
    console.error("warning: one post is valid, four score more");
  }

  const refs = posts.map((raw, i) => parsePost(raw, i));

  const handles = new Set(
    refs.map((r) => r.handle?.toLowerCase()).filter((h) => h !== undefined),
  );
  if (handles.size > 1) {
    fail("all posts must come from one X account");
  }
  const onlyHandle = refs.find((r) => r.handle !== null)?.handle ?? null;

  const seenIds = new Set<string>();
  const canonical: { id: string; url: string }[] = [];
  for (const ref of refs) {
    if (seenIds.has(ref.id)) {
      fail(`duplicate post id: ${ref.id}`);
    }
    seenIds.add(ref.id);
    const handle = ref.handle ?? onlyHandle;
    const url =
      handle === null
        ? `https://x.com/i/web/status/${ref.id}`
        : `https://x.com/${handle}/status/${ref.id}`;
    canonical.push({ id: ref.id, url });
  }
  // Numeric order by id; ids are digit strings, so compare as BigInt.
  canonical.sort((a, b) => (BigInt(a.id) < BigInt(b.id) ? -1 : 1));

  process.stdout.write(
    JSON.stringify({ posts: canonical.map((c) => c.url) }, null, 2) + "\n",
  );
}

main();
