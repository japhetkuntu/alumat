import * as React from "react";
import { cva, type VariantProps } from "class-variance-authority";
import { cn } from "../lib/utils";

const avatarVariants = cva(
  "relative flex shrink-0 overflow-hidden rounded-full",
  {
    variants: {
      size: {
        xs: "h-6 w-6 text-[10px]",
        sm: "h-8 w-8 text-[12px]",
        default: "h-10 w-10 text-[14px]",
        lg: "h-14 w-14 text-[16px]",
        xl: "h-20 w-20 text-[20px]",
      },
    },
    defaultVariants: { size: "default" },
  }
);

const Avatar = React.forwardRef<HTMLDivElement, React.HTMLAttributes<HTMLDivElement> & VariantProps<typeof avatarVariants>>(
  ({ className, size, ...props }, ref) => (
    <div
      ref={ref}
      className={cn(
        avatarVariants({ size }),
        "border border-border/40 shadow-sm",
        className
      )}
      {...props}
    />
  )
);
Avatar.displayName = "Avatar";

const AvatarImage = React.forwardRef<HTMLImageElement, React.ImgHTMLAttributes<HTMLImageElement>>(
  ({ className, alt, ...props }, ref) => (
    <img ref={ref} alt={alt ?? "Avatar"} className={cn("aspect-square h-full w-full object-cover", className)} {...props} />
  )
);
AvatarImage.displayName = "AvatarImage";

// Quiet tints only: enough to tell neighbours apart in a list without a rainbow of initials.
const FALLBACK_COLORS = [
  "bg-primary/10 text-foreground",
  "bg-slate-500/15 text-foreground",
  "bg-stone-500/20 text-foreground",
  "bg-muted text-foreground",
];

function getColorFromName(name?: string) {
  if (!name) return FALLBACK_COLORS[0];
  let hash = 0;
  for (let i = 0; i < name.length; i++) hash = name.charCodeAt(i) + ((hash << 5) - hash);
  return FALLBACK_COLORS[Math.abs(hash) % FALLBACK_COLORS.length];
}

const AvatarFallback = React.forwardRef<HTMLDivElement, React.HTMLAttributes<HTMLDivElement> & { name?: string }>(
  ({ className, name, children, ...props }, ref) => (
    <div
      ref={ref}
      className={cn(
        "flex h-full w-full items-center justify-center rounded-full font-bold tracking-tight",
        getColorFromName(name ?? (typeof children === "string" ? children : undefined)),
        className
      )}
      {...props}
    >
      {children}
    </div>
  )
);
AvatarFallback.displayName = "AvatarFallback";

export { Avatar, AvatarImage, AvatarFallback };
