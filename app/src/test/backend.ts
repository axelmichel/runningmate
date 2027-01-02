// Stands in for react-query and the commands of the backend, for tests that render with
// `app-window`. A test mocks `@tanstack/react-query` with `queries` and `invoke` with `command`.

type Mutation = {
  scope?: { id: string };
  mutationFn: (input?: unknown) => Promise<unknown>;
  onSuccess?: (result: unknown, input?: unknown) => void;
  onError?: (error: unknown) => void;
};

/**
 * What is loaded, by the first or the first two parts of the key; without an entry it is still
 * loading, and an `Error` is why it could not be.
 */
export const loaded: Record<string, unknown> = {};
type Query = { queryKey: unknown[]; queryFn: () => Promise<unknown>; enabled?: boolean };
/** The queries as last asked for, by the first two parts of the key. */
export const asked: Record<string, Query> = {};
/** What the commands answer, and those called with their arguments. */
export const answers: Record<string, unknown> = {};
export const calls: [string, unknown][] = [];
/** What was put in place of what is loaded, by the first two parts of the key. */
export const stored: Record<string, unknown> = {};
/** The queues mutations wait in for the one before. */
export const queues = new Set<string>();
/** The first parts of the keys that are out of date. */
export const outdated: unknown[] = [];

/** What came of mutations last, as long as they are the same function in every render. */
const results = new Map<unknown, unknown>();

export function resetBackend() {
  results.clear();
  queues.clear();
  for (const known of [loaded, asked, answers, stored])
    for (const key of Object.keys(known)) delete known[key];
  calls.length = 0;
  outdated.length = 0;
}

export const command = (name: string, input: unknown) => {
  calls.push([name, input]);
  const answer = answers[name];
  return answer instanceof Error ? Promise.reject(answer) : Promise.resolve(answer);
};

export const queries = {
  keepPreviousData: null,
  useQueryClient: () => ({
    invalidateQueries: (filter?: { queryKey?: unknown[] }) => {
      outdated.push(filter?.queryKey?.[0]);
      return Promise.resolve();
    },
    getQueryData: ([key]: unknown[]) => loaded[String(key)],
    setQueryData: (key: unknown[], value: unknown) => {
      stored[key.slice(0, 2).join("/")] = value;
    },
    fetchQuery: ({ queryFn }: { queryFn: () => Promise<unknown> }) => queryFn(),
  }),
  useQuery: (query: Query) => {
    const [first, both] = [String(query.queryKey[0]), query.queryKey.slice(0, 2).join("/")];
    asked[both] = query;
    const key = both in loaded ? both : first;
    const data = loaded[key];
    const error = data instanceof Error ? data : null;
    return { data: error ? undefined : data, error, isPending: !(key in loaded) };
  },
  useIsMutating: () => 0,
  useMutation: ({ scope, mutationFn, onSuccess, onError }: Mutation) => {
    if (scope) queues.add(scope.id);
    const mutateAsync = (input?: unknown) =>
      mutationFn(input).then(
        (result) => {
          results.set(mutationFn, result);
          onSuccess?.(result, input);
        },
        (error) => {
          onError?.(error);
          throw error;
        },
      );
    return {
      data: results.get(mutationFn),
      reset: () => void results.delete(mutationFn),
      isPending: false,
      mutateAsync,
      mutate: (input?: unknown) => void mutateAsync(input).catch(() => {}),
    };
  },
};

/** A page as its texts, those side by side divided by "|". */
export const textOf = (html: string) =>
  html.replace(/<[^>]*>/g, "|").replace(/[|\s]*\|[|\s]*/g, "|");
