#include "kernel.hpp"
#include <algorithm>
#include <cmath>

extern "C" int render(const float *input, float *out, const int *keys, float *values, int n, int mode) {
    mud::Kernel kernel;
    kernel.prepare(48000);
    float p[]={100,0,0,float(mode==1),0,50,0,440,0,0,4095,4095,4095,4095,4095,4095,0,0,0,0,float(mode==2),1,0,0};
    int last=0;
    for(int a=0; a<n; a+=64){
        int key=mode==2?keys[a/64]:0;
        if(last!=key) {
            if(last)kernel.setMidi(last,0);
            if(key)kernel.setMidi(key,.8f);
            last=key;
        }
        int count=std::min(64,n-a);
        float right[64];
        std::copy_n(input+a,count,out+a);
        std::copy_n(input+a,count,right);
        kernel.process(out+a,right,count,p);
        for (int i=0;i<3;++i)values[a/64*3+i]=kernel.observation(i);
    }
    return kernel.faults!=0;
}
