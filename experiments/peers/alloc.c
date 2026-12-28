// Linux MoonBit Release uses mimalloc. Count live blocks on this single thread.
#include <stdbool.h>
#include <stddef.h>
typedef struct mi_heap_s mi_heap_t;
typedef struct mi_heap_area_s mi_heap_area_t;
typedef bool visitor(const mi_heap_t *, const mi_heap_area_t *, void *, size_t, void *);
extern mi_heap_t *mi_heap_get_default(void);
extern bool mi_heap_visit_blocks(const mi_heap_t *, bool, visitor *, void *);
static bool total(const mi_heap_t *heap, const mi_heap_area_t *area, void *block,
                  size_t size, void *arg) {
  if (block != NULL) *(size_t *)arg += size;
  return true;
}
double study_alloc(void) {
  size_t bytes = 0;
  mi_heap_visit_blocks(mi_heap_get_default(), true, total, &bytes);
  return (double)bytes;
}
