/* mf_ids.c -- prints, from the Windows headers, the GUIDs, table positions and struct offsets stdlib/cutforge/cf_win.prn has written in it.
 *   x86_64-w64-mingw32-gcc -DWINVER=0x0a00 -D_WIN32_WINNT=0x0a00 tests/cutforge/mf_ids.c -o mf_ids.exe */
#define COBJMACROS
#define CINTERFACE
#include <initguid.h>
#include <windows.h>
#include <commdlg.h>
#include <mfapi.h>
#include <mfidl.h>
#include <mfreadwrite.h>
#include <stdio.h>
#include <stddef.h>
static void d(const char*n,const GUID*g){const unsigned char*p=(const void*)g;printf("%-48s ",n);for(int i=0;i<16;i++)printf("%02x",p[i]);puts("");}
#define D(x) d(#x,&x)
#define V(I,m) printf("%s.%s %d\n",#I,#m,(int)(offsetof(I##Vtbl,m)/8))
int main(){
D(MFMediaType_Video);D(MFMediaType_Audio);D(MFVideoFormat_NV12);D(MFVideoFormat_H264);D(MFAudioFormat_PCM);D(MFAudioFormat_AAC);D(MFAudioFormat_Float);
D(MF_MT_MAJOR_TYPE);D(MF_MT_SUBTYPE);D(MF_MT_FRAME_SIZE);D(MF_MT_FRAME_RATE);D(MF_MT_PIXEL_ASPECT_RATIO);D(MF_MT_INTERLACE_MODE);D(MF_MT_AVG_BITRATE);D(MF_MT_DEFAULT_STRIDE);
D(MF_MT_VIDEO_ROTATION);D(MF_MT_MINIMUM_DISPLAY_APERTURE);D(MF_MT_YUV_MATRIX);D(MF_MT_VIDEO_NOMINAL_RANGE);
D(MF_MT_AUDIO_NUM_CHANNELS);D(MF_MT_AUDIO_SAMPLES_PER_SECOND);D(MF_MT_AUDIO_BLOCK_ALIGNMENT);D(MF_MT_AUDIO_AVG_BYTES_PER_SECOND);D(MF_MT_AUDIO_BITS_PER_SAMPLE);
D(MF_PD_DURATION);D(MF_SOURCE_READER_ENABLE_VIDEO_PROCESSING);D(MF_READWRITE_ENABLE_HARDWARE_TRANSFORMS);
#ifdef MF_SOURCE_READER_ENABLE_ADVANCED_VIDEO_PROCESSING
#endif
D(MF_SOURCE_READER_ENABLE_ADVANCED_VIDEO_PROCESSING);D(MF_SINK_WRITER_DISABLE_THROTTLING);
V(IUnknown,Release);
V(IMFAttributes,GetUINT32);V(IMFAttributes,GetUINT64);V(IMFAttributes,GetGUID);V(IMFAttributes,GetBlob);V(IMFAttributes,SetUINT32);V(IMFAttributes,SetUINT64);V(IMFAttributes,SetGUID);
V(IMFSample,SetSampleTime);V(IMFSample,GetSampleTime);V(IMFSample,GetSampleDuration);V(IMFSample,SetSampleDuration);V(IMFSample,ConvertToContiguousBuffer);V(IMFSample,AddBuffer);
V(IMFMediaBuffer,Lock);V(IMFMediaBuffer,Unlock);V(IMFMediaBuffer,SetCurrentLength);
V(IMFSourceReader,SetStreamSelection);V(IMFSourceReader,GetNativeMediaType);V(IMFSourceReader,GetCurrentMediaType);V(IMFSourceReader,SetCurrentMediaType);V(IMFSourceReader,SetCurrentPosition);V(IMFSourceReader,ReadSample);V(IMFSourceReader,GetPresentationAttribute);
V(IMFSinkWriter,AddStream);V(IMFSinkWriter,SetInputMediaType);V(IMFSinkWriter,BeginWriting);V(IMFSinkWriter,WriteSample);V(IMFSinkWriter,Finalize);
printf("MF_VERSION %x OFN %d file %d flags %d defext %d title %d owner %d idx %d\n",MF_VERSION,(int)sizeof(OPENFILENAMEW),(int)offsetof(OPENFILENAMEW,lpstrFile),(int)offsetof(OPENFILENAMEW,Flags),(int)offsetof(OPENFILENAMEW,lpstrDefExt),(int)offsetof(OPENFILENAMEW,lpstrTitle),(int)offsetof(OPENFILENAMEW,hwndOwner),(int)offsetof(OPENFILENAMEW,nFilterIndex));
printf("flags eos %d changed %d err %d; matrix 709=%d 601=%d\n",MF_SOURCE_READERF_ENDOFSTREAM,MF_SOURCE_READERF_CURRENTMEDIATYPECHANGED,MF_SOURCE_READERF_ERROR,MFVideoTransferMatrix_BT709,MFVideoTransferMatrix_BT601);
}
