# Repair

[Overview](README.md)

2027-01-01 · J32 prepared driver D86DD6B1, explicitly passing the file-backed script root after matching the constructor declaration and three path anchors. Both the corrected driver and generated constructor passed syntax review. J33's independent parser record is F6C7F306 and generated constructor is 432E747C.

## Script change

The original and corrected fixture drivers are operational inputs without tracked repository paths. The first invoked driver is 476C4887 and the corrected, independently parsed driver used for the signed run is D86DD6B1ABEA5949EE3ACC6F89FB5EC57427609926861EC7518ADF4C75209C85. Generated constructor 432E747C records the after-image of the extracted text.

Review scope: capture the current file-backed script root in the wrapper, add an explicit root parameter to the generated constructor, and bind the three root uses to that parameter. The actual run reached the intended projection checks. No original repository fixture or runtime code changed.
