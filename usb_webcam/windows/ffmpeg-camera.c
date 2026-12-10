/* VDO.Ninja USB webcam output for the bundled Windows FFmpeg build. */
#include <windows.h>
#include <emmintrin.h>
#include <stdio.h>
#include "avformat.h"
#include "mux.h"
#include "libavutil/frame.h"
#include "libavutil/imgutils.h"
#include "libavutil/opt.h"

/* The reader and writer use the same OBS queue definition and slot layout. */
#include "shared-memory-queue.h"
video_queue_t *video_queue_open(void);
#include "vdon-queue.c"

typedef struct {
    const AVClass *class;
    video_queue_t *queue;
    int fps;
    unsigned int frames;
} CameraOutput;

static int open_camera(AVFormatContext *ctx)
{
    CameraOutput *out = ctx->priv_data;
    if (ctx->nb_streams != 1) return AVERROR(EINVAL);
    const AVCodecParameters *p = ctx->streams[0]->codecpar;
    if (p->codec_id != AV_CODEC_ID_WRAPPED_AVFRAME ||
        (p->height != 720 && p->height != 1080 && p->height != 2160) ||
        p->width != p->height * 16 / 9 || (out->fps != 30 && out->fps != 60))
        return AVERROR(EINVAL);
    out->queue = video_queue_create(p->width, p->height, 10000000 / out->fps);
    return out->queue ? 0 : AVERROR(EBUSY);
}

static void copy_plane(uint8_t *dst, const uint8_t *src, int stride, int width, int height)
{
    if (stride == width) memcpy(dst, src, (size_t)width * height);
    else av_image_copy_plane(dst, width, src, stride, width, height);
}

static int write_camera_frame(AVFormatContext *ctx, AVPacket *packet)
{
    CameraOutput *out = ctx->priv_data;
    video_queue_t *q = out->queue;
    if (!packet || !packet->data || packet->size != sizeof(AVFrame)) return AVERROR(EINVAL);
    const AVFrame *f = (const AVFrame *)packet->data;
    const int w = q->header->cx, h = q->header->cy;
    if (f->width != w || f->height != h ||
        (f->format != AV_PIX_FMT_NV12 && f->format != AV_PIX_FMT_YUV420P))
        return AVERROR(EINVAL);

    const uint32_t inc = ++q->header->write_idx;
    const unsigned slot = inc % 3;
    uint8_t *dst = q->frame[slot];
    copy_plane(dst, f->data[0], f->linesize[0], w, h);
    dst += (size_t)w * h;
    if (f->format == AV_PIX_FMT_NV12) {
        copy_plane(dst, f->data[1], f->linesize[1], w, h / 2);
    } else {
        /* All advertised chroma widths are divisible by 16. Interleave into
           the consumer's NV12 slot without allocating an intermediate frame. */
        for (int y = 0; y < h / 2; ++y) {
            const uint8_t *u = f->data[1] + (ptrdiff_t)y * f->linesize[1];
            const uint8_t *v = f->data[2] + (ptrdiff_t)y * f->linesize[2];
            for (int x = 0; x < w / 2; x += 16) {
                const __m128i a = _mm_loadu_si128((const __m128i *)(u + x));
                const __m128i b = _mm_loadu_si128((const __m128i *)(v + x));
                _mm_storeu_si128((__m128i *)(dst + 2*x), _mm_unpacklo_epi8(a, b));
                _mm_storeu_si128((__m128i *)(dst + 2*x + 16), _mm_unpackhi_epi8(a, b));
            }
            dst += w;
        }
    }
    *q->ts[slot] = GetTickCount64() * 10000;
    InterlockedExchange((volatile LONG *)&q->header->read_idx, (LONG)inc);
    q->header->state = SHARED_QUEUE_STATE_READY;
    if (++out->frames == 1 || out->frames % 15 == 0) {
        fputs("vdon-frame\n", stderr);
        fflush(stderr);
    }
    return 0;
}

static void close_camera(AVFormatContext *ctx)
{
    CameraOutput *out = ctx->priv_data;
    video_queue_close(out->queue);
    out->queue = NULL;
}

static const AVOption options[] = {
    { "camera_fps", "Virtual camera frame rate", offsetof(CameraOutput, fps),
      AV_OPT_TYPE_INT, { .i64 = 30 }, 30, 60, AV_OPT_FLAG_ENCODING_PARAM },
    { NULL }
};
static const AVClass camera_class = {
    .class_name = "VDO.Ninja Camera", .item_name = av_default_item_name,
    .option = options, .version = LIBAVUTIL_VERSION_INT,
};
const FFOutputFormat ff_vdon_camera_muxer = {
    .p.name = "vdon_camera", .p.long_name = "VDO.Ninja Camera",
    .p.video_codec = AV_CODEC_ID_WRAPPED_AVFRAME,
    .p.flags = AVFMT_NOFILE | AVFMT_NOTIMESTAMPS | AVFMT_VARIABLE_FPS,
    .p.priv_class = &camera_class, .priv_data_size = sizeof(CameraOutput),
    .write_header = open_camera, .write_packet = write_camera_frame, .deinit = close_camera,
    .interleave_packet = ff_interleave_packet_passthrough,
};
