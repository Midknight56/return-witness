export function ReadNotices({ notices }: { notices: readonly string[] }) {
  return notices.length > 0 && <div class="stack" role="status">
    {notices.map((notice, index) => <p class="flush rw-wrap" key={index}>{notice}</p>)}
  </div>;
}
