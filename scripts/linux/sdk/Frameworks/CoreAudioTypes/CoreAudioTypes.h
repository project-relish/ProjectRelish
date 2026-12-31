/* CoreAudio's basic types, the part the audio driver uses. Written for relish (MIT). */
#ifndef _RELISH_COREAUDIOTYPES_H
#define _RELISH_COREAUDIOTYPES_H
#include <MacTypes.h>
typedef UInt32 AudioFormatID, AudioFormatFlags;
typedef struct {
	Float64 mSampleRate;
	AudioFormatID mFormatID;
	AudioFormatFlags mFormatFlags;
	UInt32 mBytesPerPacket, mFramesPerPacket, mBytesPerFrame, mChannelsPerFrame, mBitsPerChannel, mReserved;
} AudioStreamBasicDescription;
typedef struct { Float64 mMinimum, mMaximum; } AudioValueRange;
typedef struct {
	SInt16 mSubframes, mSubframeDivisor;
	UInt32 mCounter, mType, mFlags;
	SInt16 mHours, mMinutes, mSeconds, mFrames;
} SMPTETime;
typedef struct {
	Float64 mSampleTime;
	UInt64 mHostTime;
	Float64 mRateScalar;
	UInt64 mWordClockTime;
	SMPTETime mSMPTETime;
	UInt32 mFlags, mReserved;
} AudioTimeStamp;
enum { kAudioFormatLinearPCM = 'lpcm' };
enum { kAudioFormatFlagIsFloat = 1u << 0, kAudioFormatFlagIsBigEndian = 1u << 1, kAudioFormatFlagIsSignedInteger = 1u << 2, kAudioFormatFlagIsPacked = 1u << 3 };
#endif
