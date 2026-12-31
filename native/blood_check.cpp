// One process, same buffers, unchanged C++ reference vs the actual Blood ABI.
// Build without SCRIBA_BLOOD so the inline functions below stay independent.
#include "audio.hpp"
#include "calls.hpp"
#include "desktop.hpp"
#include "voices.hpp"
#include "timeline.hpp"
#include <scriba_blood.h>
#include <chrono>
#include <cstdio>
#include <random>

#define REQUIRE(x) do { if (!(x) || blood_last_trap_code()) { \
    std::fprintf(stderr,"line %d: %s (trap %d)\n",__LINE__,#x,blood_last_trap_code()); return 1; } } while(false)

static std::vector<float> reference(const std::vector<uint8_t>& input, int rate, int channels) {
    std::vector<float> out;
    out.reserve(input.size()/2/channels*16000/rate);
    int left=rate;
    double sum=0;
    for(size_t i=0;i<input.size();) {
        int mono=0;
        for(int c=0;c<channels;++c,i+=2)
            mono+=int16_t(input[i] | int(input[i+1])<<8);
        int ticks=16000;
        while(ticks) {
            const int take=std::min(left,ticks);
            sum+=double(mono)*take;
            ticks-=take;
            left-=take;
            if(!left) {
                out.push_back(float(sum/(rate*32768.*channels)));
                sum=0;
                left=rate;
            }
        }
    }
    return out;
}

int main(int argc,char**) {
    using namespace scriba;
    std::mt19937 rng(237);
    for (int bits=0;bits<2048;++bits) {
        for (int t : {-1,0,1,2,3}) {
            auto bit=[&](int i){return (bits & (1<<i))!=0;};
            Poll p{bit(0),bit(1),bit(2),bit(3),bit(4),bit(5),bit(6),bit(7),bit(8),bit(9),
                   3.,double(2+t),0.,double(t+1),double(t),2.};
            REQUIRE(scriba_decide(p.idle,p.grace,p.active,p.different,p.changed,p.closed,p.held,p.window,
                p.has_title,p.same,bit(10),p.now,p.deadline,p.since,p.maximum,p.threshold,p.gap)
                == p.decide(bit(10)));
        }
    }
    for(int m=0;m<1440;++m) {
        for(int step : {-1,0,1,5,15,60,90,1440}) {
            for(int d : {-1,0,1})
                REQUIRE(scriba_round_minutes(m,step,d)==round_minutes(m,step,d));
            int end=-2;
            auto expected=suggest(m,m+1,m==1439,90,0,1,step);
            REQUIRE(scriba_suggest(m,m+1,m==1439,90,0,1,step,&end)==expected.first);
            REQUIRE(end==expected.second);
        }
    }
    for(int rate : {8000,11025,16000,22050,32000,44100,48000,96000,384000}) {
        for(int channels : {1,2,6,32}) {
            for(int n : {0,1,rate/3,rate}) {
                std::vector<uint8_t> bytes(size_t(n)*channels*2);
                for(auto& b:bytes) b=uint8_t(rng());
                auto expected=reference(bytes,rate,channels);
                std::vector<float> actual(expected.size());
                REQUIRE(scriba_resample(bytes.data(),bytes.size(),rate,channels,actual.data(),actual.size()));
                REQUIRE(actual==expected);
                REQUIRE(scriba_peak(bytes.data(),bytes.size())==pcm_peak(bytes.data(),bytes.size()));
                auto header=wav_header(rate,channels,0);
                auto data=reinterpret_cast<uint8_t*>(header.data());
                REQUIRE(scriba_wave_format(data,44));
                REQUIRE(scriba_wave_stale(data,44,bytes.size())==(n>0));
                REQUIRE(scriba_wave_patch(data,44,bytes.size()));
                REQUIRE(header==wav_header(rate,channels,bytes.size()));
            }
        }
    }
    for(int i=0;i<1000;++i) {
        Embedding a(i%257),b(a.size()),out(a.size());
        for(auto& v:a) v=float(int(rng()%200)-100)/100.f;
        for(auto& v:b) v=float(int(rng()%200)-100)/100.f;
        REQUIRE(std::abs(cosine(a,b)-scriba_cosine(a.data(),a.size(),b.data(),b.size()))<1e-6);
        REQUIRE(scriba_combine(a.data(),a.size(),3,b.data(),b.size(),2,out.data(),out.size()));
        REQUIRE(out==combine(a,3,b,2));
        std::vector<Span> segments,voices;
        std::vector<scriba_Span> x,y;
        for(int j=0;j<i%19;++j) {
            double start=rng()%50;
            segments.emplace_back(start,start+3);
            x.push_back({start,start+3});
            double at=rng()%50;
            voices.emplace_back(at,at+7);
            y.push_back({at,at+7});
        }
        std::vector<int> result(x.size());
        REQUIRE(scriba_assign(x.data(),x.size(),y.data(),y.size(),result.data(),result.size()));
        REQUIRE(result==assign(segments,voices));
    }
    std::puts("C++/Blood differential checks OK");
    if(argc==1) return 0;
    using Clock=std::chrono::steady_clock;
    for (int rate : {16000,44100,48000}) {
        const int channels=rate==16000 ? 1 : 2;
        std::vector<uint8_t> data(rate*channels*2);
        for(auto& b:data) b=uint8_t(rng());
        for (int series=0;series<10;++series) {
            const bool blood=(series%2)==1;
            double checksum=0;
            const auto t=Clock::now();
            for(int j=0;j<400;++j) {
                std::vector<float> out;
                if(blood) {
                    out.resize(16000);
                    REQUIRE(scriba_resample(data.data(),data.size(),rate,channels,out.data(),out.size()));
                } else out=reference(data,rate,channels);
                checksum+=out[j];
            }
            auto ms=std::chrono::duration<double,std::milli>(Clock::now()-t).count();
            std::printf("%d,%d,%s,%.3f,%.6f\n",rate,channels,blood?"Blood":"C++",ms,checksum);
        }
    }
}
