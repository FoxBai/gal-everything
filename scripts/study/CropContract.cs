namespace GalEverything;
// The trial doesn't link WPF's PDF viewer. Only its persisted annotations are referenced.
internal record PageCrop(double X,double Y,double Width,double Height);
