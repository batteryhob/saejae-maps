// D. The surveyed bank is encoded in eight-centimetre steps around 0.5.
uniform sampler2D site : filter_linear,repeat_disable;
uniform sampler2D wash_field : filter_linear,repeat_disable;
uniform bool freeze=false;
