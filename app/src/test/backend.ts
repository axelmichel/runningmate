// Stands in for react-query and the commands of the backend, for tests that render with
// `app-window`. A test mocks `@tanstack/react-query` with `queries` and `invoke` with `command`.

type Mutation = {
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
/** The first parts of the keys that are out of date. */
export const outdated: unknown[] = [];

export function resetBackend() {
  for (const known of [loaded, asked, answers])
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
    setQueryData: () => {},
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
  useMutation: ({ mutationFn, onSuccess, onError }: Mutation) => {
    const mutateAsync = (input?: unknown) =>
      mutationFn(input).then(
        (result) => onSuccess?.(result, input),
        (error) => {
          onError?.(error);
          throw error;
        },
      );
    return {
      isPending: false,
      mutateAsync,
      mutate: (input?: unknown) => void mutateAsync(input).catch(() => {}),
    };
  },
};

/** A page as its texts, those side by side divided by "|". */
export const textOf = (html: string) =>
  html.replace(/<[^>]*>/g, "|").replace(/[|\s]*\|[|\s]*/g, "|");
