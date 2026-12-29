#include <jni.h>
#include <stdlib.h>

// Only synchronous Swift validations entered on this caller use the platform provider.
static _Thread_local JNIEnv *calling_env;
int hf_digest(const jbyte *input, int size, jbyte *out) {
    JNIEnv *env = calling_env;
    if (!env || (*env)->PushLocalFrame(env, 8) < 0) return 0;
    int ok = 0;
    jclass cls = (*env)->FindClass(env,"java/security/MessageDigest");
    if (!cls) goto done;
    jmethodID make = (*env)->GetStaticMethodID(env,cls,"getInstance","(Ljava/lang/String;)Ljava/security/MessageDigest;");
    if (!make) goto done;
    jmethodID digest = (*env)->GetMethodID(env,cls,"digest","([B)[B");
    if (!digest) goto done;
    jstring name = (*env)->NewStringUTF(env,"SHA-256");
    if (!name) goto done;
    jobject instance = (*env)->CallStaticObjectMethod(env,cls,make,name);
    if ((*env)->ExceptionCheck(env) || !instance) goto done;
    jbyteArray bytes = (*env)->NewByteArray(env,size);
    if (!bytes) goto done;
    (*env)->SetByteArrayRegion(env,bytes,0,size,input);
    if ((*env)->ExceptionCheck(env)) goto done;
    jbyteArray result = (*env)->CallObjectMethod(env,instance,digest,bytes);
    if ((*env)->ExceptionCheck(env) || !result || (*env)->GetArrayLength(env,result)!=32) goto done;
    (*env)->GetByteArrayRegion(env,result,0,32,out);
    ok = !(*env)->ExceptionCheck(env);
done:
    if ((*env)->ExceptionCheck(env)) (*env)->ExceptionClear(env);
    (*env)->PopLocalFrame(env,NULL);
    return ok;
}

extern void *hf_call(jint, const void *, jint, jint *);

JNIEXPORT jbyteArray JNICALL Java_app_hashfleet_preview_Fleet_call(
    JNIEnv *env, jclass type, jint op, jbyteArray data) {
    jint size = (*env)->GetArrayLength(env, data);
    jbyte *input = size ? (*env)->GetByteArrayElements(env, data, NULL) : NULL;
    if (size && !input) return NULL;
    jint count = 0;
    jbyte empty = 0;
    calling_env = env;
    void *result = hf_call(op, size ? input : &empty, size, &count);
    calling_env = NULL;
    if (size) (*env)->ReleaseByteArrayElements(env, data, input, JNI_ABORT);
    if (!result) return NULL;
    jbyteArray output = (*env)->NewByteArray(env, count);
    if (output) (*env)->SetByteArrayRegion(env, output, 0, count, result);
    free(result);
    return output;
}
