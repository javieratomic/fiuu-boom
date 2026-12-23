**FREE
dcl-pr sysconf int(20) extproc('sysconf');
  cual int(10) value;
end-pr;
dcl-proc cuantosNucleos;
  dcl-pi *n int(10);
  end-pi;
  return sysconf(58);   // _SC_NPROCESSORS_ONLN en macOS
end-proc;
