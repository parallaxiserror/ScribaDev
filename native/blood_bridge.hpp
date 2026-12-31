#pragma once
#ifdef SCRIBA_BLOOD
#include <scriba_blood.h>
#include <stdexcept>

namespace scriba {
template<class T>
inline T blood_checked(T result) {
    // A zero return alone is ambiguous. Read the trap on the calling thread
    // before making any other call into the Blood runtime.
    if (blood_last_trap_code()) throw std::runtime_error(blood_last_trap_msg());
    return result;
}
}
#endif
