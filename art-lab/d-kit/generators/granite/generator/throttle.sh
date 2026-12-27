# Linux, single-CPU production tools. Source this at the start of each driver.
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 MKL_NUM_THREADS=1
export LP_NUM_THREADS=1 NUMEXPR_NUM_THREADS=1 MAGICK_THREAD_LIMIT=1
if [[ ${ROCK_NICED:-0} != 1 ]]; then
    export ROCK_NICED=1
    allowed=$(awk '/^Cpus_allowed_list:/{print $2}' /proc/self/status)
    cpu=${ROCK_CPU:-${allowed%%[,-]*}}
    exec nice -n 16 taskset -c "$cpu" bash "$0" "$@"
fi
