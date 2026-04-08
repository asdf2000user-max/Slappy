#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/hidsystem/IOHIDEventSystemClient.h>
#include <IOKit/hidsystem/IOHIDServiceClient.h>
#include <stdio.h>
#include <stdbool.h>

typedef struct __IOHIDEvent *IOHIDEventRef;
extern IOHIDEventRef IOHIDServiceClientCopyEvent(IOHIDServiceClientRef service, int64_t type, int32_t options, int64_t timestamp);
extern double IOHIDEventGetFloatValue(IOHIDEventRef event, int32_t field);
extern int64_t IOHIDEventGetIntegerValue(IOHIDEventRef event, int32_t field);
extern int32_t IOHIDEventGetType(IOHIDEventRef event);

static long cf_to_long(CFTypeRef value, long fallback) {
    if (!value || CFGetTypeID(value) != CFNumberGetTypeID()) return fallback;
    long out = fallback;
    CFNumberGetValue((CFNumberRef)value, kCFNumberLongType, &out);
    return out;
}

static void describe_service(IOHIDServiceClientRef service, CFIndex index) {
    CFTypeRef product = IOHIDServiceClientCopyProperty(service, CFSTR("Product"));
    CFTypeRef usagePage = IOHIDServiceClientCopyProperty(service, CFSTR("PrimaryUsagePage"));
    CFTypeRef usage = IOHIDServiceClientCopyProperty(service, CFSTR("PrimaryUsage"));
    CFTypeRef transport = IOHIDServiceClientCopyProperty(service, CFSTR("Transport"));

    char productBuf[256] = "-";
    char transportBuf[256] = "-";
    if (product && CFGetTypeID(product) == CFStringGetTypeID()) {
        CFStringGetCString((CFStringRef)product, productBuf, sizeof(productBuf), kCFStringEncodingUTF8);
    }
    if (transport && CFGetTypeID(transport) == CFStringGetTypeID()) {
        CFStringGetCString((CFStringRef)transport, transportBuf, sizeof(transportBuf), kCFStringEncodingUTF8);
    }

    printf("service[%03ld] product=%s usagePage=%ld usage=%ld transport=%s\n",
           (long)index, productBuf, cf_to_long(usagePage, -1), cf_to_long(usage, -1), transportBuf);

    if (product) CFRelease(product);
    if (usagePage) CFRelease(usagePage);
    if (usage) CFRelease(usage);
    if (transport) CFRelease(transport);
}

int main(void) {
    IOHIDEventSystemClientRef client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault);
    if (!client) return 1;

    CFArrayRef services = IOHIDEventSystemClientCopyServices(client);
    if (!services) return 2;

    CFIndex count = CFArrayGetCount(services);
    for (CFIndex i = 0; i < count; i++) {
        IOHIDServiceClientRef service = (IOHIDServiceClientRef)CFArrayGetValueAtIndex(services, i);
        if (!service) continue;

        CFTypeRef usagePage = IOHIDServiceClientCopyProperty(service, CFSTR("PrimaryUsagePage"));
        CFTypeRef builtIn = IOHIDServiceClientCopyProperty(service, CFSTR("Built-In"));
        CFTypeRef transport = IOHIDServiceClientCopyProperty(service, CFSTR("Transport"));
        long page = cf_to_long(usagePage, -1);
        bool isBuiltIn = builtIn == kCFBooleanTrue;
        bool isSPU = false;
        if (transport && CFGetTypeID(transport) == CFStringGetTypeID()) {
            isSPU = CFStringCompare((CFStringRef)transport, CFSTR("SPU"), 0) == kCFCompareEqualTo;
        }

        if (page == 32 || page == 65280 || isSPU) {
            describe_service(service, i);
            for (int type = 1; type <= 32; type++) {
                IOHIDEventRef event = IOHIDServiceClientCopyEvent(service, type, 0, 0);
                if (!event) continue;
                int32_t actualType = IOHIDEventGetType(event);
                double f0 = IOHIDEventGetFloatValue(event, type << 16);
                double f1 = IOHIDEventGetFloatValue(event, (type << 16) + 1);
                double f2 = IOHIDEventGetFloatValue(event, (type << 16) + 2);
                long i0 = IOHIDEventGetIntegerValue(event, type << 16);
                long i1 = IOHIDEventGetIntegerValue(event, (type << 16) + 1);
                long i2 = IOHIDEventGetIntegerValue(event, (type << 16) + 2);
                printf("  event type=%d actual=%d float=[%.6f %.6f %.6f] int=[%ld %ld %ld]\n", type, actualType, f0, f1, f2, i0, i1, i2);
                CFRelease(event);
            }
        }

        if (usagePage) CFRelease(usagePage);
        if (builtIn) CFRelease(builtIn);
        if (transport) CFRelease(transport);
    }

    CFRelease(services);
    CFRelease(client);
    return 0;
}
