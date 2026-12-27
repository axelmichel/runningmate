// Stands in for react-query and the commands of the backend, for tests that render with
// `app-window`. A test mocks `@tanstack/react-query` with `queries` and `invoke` with `command`.

type Mutation = {
  mutationFn: (input?: unknown) => Promise<unknown>;
  onSuccess?: (result: unknown, input?: unknown) => void;
  onError?: (error: unknown) => void;
};

/** What is loaded, by the first part of the key; without an entry it is still loading. */
export const loaded: Record<string, unknown> = {};
/** What the commands answer, and those called with their arguments. */
export const answers: Record<string, unknown> = {};
export const calls: [string, unknown][] = [];

export function resetBackend() {
  for (const known of [loaded, answers]) for (const key of Object.keys(known)) delete known[key];
  calls.length = 0;
}

export const command = (name: string, input: unknown) => {
  calls.push([name, input]);
  const answer = answers[name];
  return answer instanceof Error ? Promise.reject(answer) : Promise.resolve(answer);
};

export const queries = {
  useQueryClient: () => ({
    invalidateQueries: () => Promise.resolve(),
    setQueryData: () => {},
    fetchQuery: ({ queryFn }: { queryFn: () => Promise<unknown> }) => queryFn(),
  }),
  useQuery: ({ queryKey }: { queryKey: string[] }) => ({
    data: loaded[queryKey[0]],
    isPending: !(queryKey[0] in loaded),
  }),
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
