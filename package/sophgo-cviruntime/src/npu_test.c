// SPDX-License-Identifier: Apache-2.0
/*
 * npu_test: minimal smoke test and benchmark for the Sophgo TPU runtime
 * (cviruntime, cv181x back end).
 *
 *   npu_test MODEL.cvimodel [N]
 *
 * Loads the model, prints the input and output tensors, fills every input
 * with a fixed byte pattern, runs N inferences (default 20) and prints the
 * time per inference and a checksum of every output tensor.
 *
 * Exit status: 0 success, 1 usage or runtime error, 3 the outputs changed
 * between runs although the inputs were identical.
 */
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include "cviruntime.h"

static const char *fmt_name(CVI_FMT f)
{
	switch (f) {
	case CVI_FMT_FP32:   return "fp32";
	case CVI_FMT_INT32:  return "int32";
	case CVI_FMT_UINT32: return "uint32";
	case CVI_FMT_BF16:   return "bf16";
	case CVI_FMT_INT16:  return "int16";
	case CVI_FMT_UINT16: return "uint16";
	case CVI_FMT_INT8:   return "int8";
	case CVI_FMT_UINT8:  return "uint8";
	}
	return "?";
}

static void print_tensors(const char *what, CVI_TENSOR *t, int32_t n)
{
	printf("%s: %d\n", what, (int)n);
	for (int32_t i = 0; i < n; i++) {
		CVI_SHAPE s = CVI_NN_TensorShape(&t[i]);

		printf("  [%d] %s shape (", (int)i, CVI_NN_TensorName(&t[i]));
		for (size_t d = 0; d < s.dim_size && d < CVI_DIM_MAX; d++)
			printf("%s%d", d ? "," : "", (int)s.dim[d]);
		printf(") fmt %s count %zu bytes %zu qscale %g zero_point %d"
		       " pixel_format %d aligned %d paddr 0x%" PRIx64 "\n",
		       fmt_name(t[i].fmt), CVI_NN_TensorCount(&t[i]),
		       CVI_NN_TensorSize(&t[i]),
		       (double)CVI_NN_TensorQuantScale(&t[i]),
		       CVI_NN_TensorQuantZeroPoint(&t[i]),
		       (int)t[i].pixel_format, (int)t[i].aligned,
		       t[i].paddr);
	}
}

/* Fixed, position dependent pattern; the same for every run. */
static void fill_pattern(uint8_t *p, size_t n, unsigned seed)
{
	for (size_t i = 0; i < n; i++)
		p[i] = (uint8_t)((i * 31u + (i >> 8) * 7u + seed * 13u + 5u) & 0xff);
}

/* FNV-1a, 64 bit. */
static uint64_t checksum(const uint8_t *p, size_t n)
{
	uint64_t h = 0xcbf29ce484222325ull;

	for (size_t i = 0; i < n; i++) {
		h ^= p[i];
		h *= 0x100000001b3ull;
	}
	return h;
}

static double now_ms(void)
{
	struct timespec ts;

	clock_gettime(CLOCK_MONOTONIC, &ts);
	return ts.tv_sec * 1e3 + ts.tv_nsec / 1e6;
}

int main(int argc, char **argv)
{
	CVI_MODEL_HANDLE model = NULL;
	CVI_TENSOR *in = NULL, *out = NULL;
	int32_t in_num = 0, out_num = 0;
	int32_t major = 0, minor = 0;
	uint64_t *first = NULL;
	int unstable = 0;
	long runs = 20;
	double t0, t, sum = 0, min = 0, max = 0;
	CVI_RC rc;

	if (argc < 2 || argc > 3) {
		fprintf(stderr, "usage: %s MODEL.cvimodel [N]\n", argv[0]);
		return 1;
	}
	if (argc == 3) {
		char *end;

		runs = strtol(argv[2], &end, 10);
		if (*end || runs < 1) {
			fprintf(stderr, "bad run count '%s'\n", argv[2]);
			return 1;
		}
	}

	t0 = now_ms();
	rc = CVI_NN_RegisterModel(argv[1], &model);
	if (rc != CVI_RC_SUCCESS) {
		fprintf(stderr, "CVI_NN_RegisterModel(%s) failed: %d\n", argv[1], rc);
		return 1;
	}
	rc = CVI_NN_GetInputOutputTensors(model, &in, &in_num, &out, &out_num);
	if (rc != CVI_RC_SUCCESS) {
		fprintf(stderr, "CVI_NN_GetInputOutputTensors failed: %d\n", rc);
		CVI_NN_CleanupModel(model);
		return 1;
	}
	t = now_ms() - t0;

	CVI_NN_GetModelVersion(model, &major, &minor);
	printf("model %s: version %d.%d target %s, load %.3f ms\n", argv[1],
	       (int)major, (int)minor, CVI_NN_GetModelTarget(model), t);
	print_tensors("inputs", in, in_num);
	print_tensors("outputs", out, out_num);

	first = calloc(out_num > 0 ? (size_t)out_num : 1, sizeof(*first));
	if (!first) {
		fprintf(stderr, "out of memory\n");
		CVI_NN_CleanupModel(model);
		return 1;
	}

	for (long r = 0; r < runs; r++) {
		for (int32_t i = 0; i < in_num; i++) {
			uint8_t *p = CVI_NN_TensorPtr(&in[i]);

			if (!p) {
				fprintf(stderr, "input %d has no buffer\n", (int)i);
				CVI_NN_CleanupModel(model);
				return 1;
			}
			fill_pattern(p, CVI_NN_TensorSize(&in[i]), (unsigned)i);
		}

		t0 = now_ms();
		rc = CVI_NN_Forward(model, in, in_num, out, out_num);
		t = now_ms() - t0;
		if (rc != CVI_RC_SUCCESS) {
			fprintf(stderr, "CVI_NN_Forward failed on run %ld: %d\n", r, rc);
			CVI_NN_CleanupModel(model);
			return 1;
		}
		sum += t;
		if (r == 0 || t < min)
			min = t;
		if (r == 0 || t > max)
			max = t;

		for (int32_t i = 0; i < out_num; i++) {
			uint8_t *p = CVI_NN_TensorPtr(&out[i]);
			uint64_t h;

			if (!p) {
				fprintf(stderr, "output %d has no buffer\n", (int)i);
				CVI_NN_CleanupModel(model);
				return 1;
			}
			h = checksum(p, CVI_NN_TensorSize(&out[i]));
			if (r == 0) {
				first[i] = h;
			} else if (h != first[i]) {
				fprintf(stderr, "run %ld: output %d (%s) checksum"
					" %016" PRIx64 " differs from run 0 %016" PRIx64 "\n",
					r, (int)i, CVI_NN_TensorName(&out[i]), h, first[i]);
				unstable = 1;
			}
		}
	}

	printf("runs %ld: min %.3f avg %.3f max %.3f ms\n", runs, min,
	       sum / (double)runs, max);
	for (int32_t i = 0; i < out_num; i++)
		printf("output [%d] %s fnv1a64 %016" PRIx64 "\n", (int)i,
		       CVI_NN_TensorName(&out[i]), first[i]);
	printf("outputs identical across runs: %s\n", unstable ? "NO" : "yes");
	free(first);

	rc = CVI_NN_CleanupModel(model);
	if (rc != CVI_RC_SUCCESS) {
		fprintf(stderr, "CVI_NN_CleanupModel failed: %d\n", rc);
		return 1;
	}
	return unstable ? 3 : 0;
}
