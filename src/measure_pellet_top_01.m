function measure_pellet_top_01(imagePath, outputFolder)
% Measure projected pellet dimensions from the calibrated example photograph.
repository = fileparts(fileparts(mfilename('fullpath')));
if nargin < 1 || isempty(imagePath)
    imagePath = fullfile(repository,'examples','images','pellet_top_01.jpg');
end
if nargin < 2 || isempty(outputFolder)
    outputFolder = fullfile(repository,'results');
end
if ~isfolder(outputFolder)
    [created,message] = mkdir(outputFolder);
    assert(created,'Could not create output folder: %s',message);
end
I = imread(imagePath);
[h,w,~] = size(I);
% Orient the photograph with the steel ruler above the pellets.
xr = round(w*[.14 .89]);
yr = round(h*[.13 .18]);
top = I(yr(1):yr(2),xr(1):xr(2),1);
bottom = I(h-yr(2):h-yr(1),xr(1):xr(2),1);
if median(top(:)) < median(bottom(:))
    I = rot90(I,2);
end

% Nominal tick locations read from the displayed photograph. Refine each
% center by searching for the dark tick at the top edge of the ruler.
sx = w/3669;
sy = h/2752;
nominal = [557 811 1065 1317 1567 1816 2065 2316 2567 2820 3075 3331 3583];
tickX = zeros(size(nominal));
gray = double(rgb2gray(I));
for k = 1:numel(nominal)
    cols = round(nominal(k)*sx) + (-9:9);
    darkness = mean(gray(round((383:399)*sy),cols),1);
    [~,j] = min(darkness);
    assert(j>1 && j<numel(cols),'Ruler tick is at the edge of its search window.');
    tickX(k) = cols(j);
end
tickMm = 10:10:130;
fitCoefficients = polyfit(tickMm,tickX,1);
pxPerMm = fitCoefficients(1);
fitResidual = tickX - polyval(fitCoefficients,tickMm);
scale30 = (tickX(4:end)-tickX(1:end-3))/30;
fprintf('Scale %.4f px/mm; local 30 mm range %.4f to %.4f px/mm; max fit residual %.2f px\n', ...
    pxPerMm,min(scale30),max(scale30),max(abs(fitResidual)));
disp([tickMm; tickX]);

% Crop around the pellets while excluding the ruler and image borders.
xBounds = round([560 3340]*sx);
yBounds = round([725 2300]*sy);
roi = I(yBounds(1):yBounds(2),xBounds(1):xBounds(2),:);
red = imgaussfilt(double(roi(:,:,1)),1);
green = imgaussfilt(double(roi(:,:,2)),1);
thresholds = [120 135 150];
passes = cell(size(thresholds));
% Manually mark the centers of the four pellets in the tight cluster.
clusterCenters = round([2617 1167; 2554 1250; 2667 1274; 2600 1375] .* [sx sy]);
clusterCenters = clusterCenters - [xBounds(1)-1 yBounds(1)-1];
for k = 1:numel(thresholds)
    passes{k} = measureAtThreshold(red,green,thresholds(k),pxPerMm,xBounds,yBounds,clusterCenters);
end
M = passes{2};
assert(~isempty(M), 'No pellets could be measured.');
centers = vertcat(M.center);
[~,order] = sortrows(centers,[1 2]);
M = M(order);
centers = vertcat(M.center);
n = numel(M);
values = vertcat(M.measurements);
columnNames = {'MaxFeret_mm','MinFeret_mm','EquivalentDiameter_mm','ProjectedArea_mm2'};
T = [table((1:n)',centers(:,1),centers(:,2), ...
    'VariableNames',{'Pellet_ID','Image_X_px','Image_Y_px'}), ...
    array2table(values,'VariableNames',columnNames)];
writetable(T,fullfile(outputFolder,'pellet_top_01_measurements.csv'));

quantiles = prctile(values,[25 75],1);
S = table(string(columnNames)',repmat(n,4,1),mean(values,1)',std(values,0,1)', ...
    median(values,1)',quantiles(1,:)',quantiles(2,:)',min(values,[],1)',max(values,[],1)', ...
    'VariableNames',{'Metric','N','Mean','Sample_SD','Median','Q1','Q3','Min','Max'});
writetable(S,fullfile(outputFolder,'pellet_top_01_statistics.csv'));
disp(S);
for k = 1:numel(thresholds)
    v = vertcat(passes{k}.measurements);
    fprintf('Threshold %d: n=%d; means %.4f %.4f %.4f %.4f\n', ...
        thresholds(k),numel(passes{k}),mean(v,1));
end

figureOverlay = figure('Visible','off','Color','white','Position',[30 30 1500 900]);
closeOverlay = onCleanup(@() close(figureOverlay));
ax = axes(figureOverlay,'Position',[.025 .04 .95 .89]);
imshow(roi,'Parent',ax);
hold(ax,'on');
title(ax,sprintf('pellet\\_top\\_01 | %d measured pellets',n),'FontSize',17);
for k = 1:n
    boundary = M(k).boundary;
    plot(ax,boundary(:,2),boundary(:,1),'-','Color',[.05 1 .56],'LineWidth',1.0);
    center = M(k).center - [xBounds(1)-1 yBounds(1)-1];
    text(ax,center(1),center(2),string(k),'HorizontalAlignment','center', ...
        'VerticalAlignment','middle','Color',[.07 .09 .10],'BackgroundColor',[1 1 .90], ...
        'FontSize',8,'FontWeight','bold','Margin',1);
end
barStart = round(size(roi,2)*.05);
barY = round(size(roi,1)*.92);
plot(ax,[barStart barStart+10*pxPerMm],[barY barY],'w-','LineWidth',3);
text(ax,barStart+5*pxPerMm,barY-24,'10 mm','HorizontalAlignment','center', ...
    'FontSize',10,'Color','w','FontWeight','bold');
exportgraphics(figureOverlay,fullfile(outputFolder,'pellet_top_01_overlay.png'),'Resolution',130);

distribution = figure('Visible','off','Color','white','Position',[40 40 1050 400]);
closeDistribution = onCleanup(@() close(distribution));
tiles = tiledlayout(distribution,1,3,'TileSpacing','compact','Padding','compact');
labels = {'Maximum Feret diameter','Minimum Feret diameter','Equivalent circular diameter'};
colors = [.05 .38 .60; .05 .51 .43; .40 .30 .67];
for k = 1:3
    ax = nexttile(tiles);
    histogram(ax,values(:,k),'BinWidth',.15,'FaceColor',colors(k,:),'EdgeColor','white');
    xline(ax,median(values(:,k)),'k--','Median','LabelVerticalAlignment','middle');
    title(ax,labels{k});
    xlabel(ax,'Diameter (mm)');
    ylabel(ax,'Pellets');
    grid(ax,'on');
end
title(tiles,sprintf('Projected pellet size (n = %d)',n));
exportgraphics(distribution,fullfile(outputFolder,'pellet_top_01_distribution.png'),'Resolution',150);
end

function M = measureAtThreshold(red,green,threshold,pxPerMm,xBounds,yBounds,clusterCenters)
foreground = (red > threshold) & (red-green > -12);
foreground = bwareaopen(imclose(foreground,strel('disk',2)),1000);
holes = imfill(foreground,'holes') & ~foreground;
foreground = foreground | (holes & ~bwareaopen(holes,80));
D = bwdist(~foreground);
markers = imregionalmax(imhmax(D,8)) & D>24;
for k = 1:size(clusterCenters,1)
    x = clusterCenters(k,1);
    y = clusterCenters(k,2);
    assert(D(y,x)>25,'A manually specified center is outside the pellet interior.');
    rows = y + (-42:42);
    cols = x + (-42:42);
    markers(rows,cols) = false;
    markers(y,x) = true;
end
labels = watershed(imimposemin(-D,markers | ~foreground));
labels(~foreground) = 0;
regions = regionprops(labels,'Area','Centroid','ConvexHull','PixelIdxList');
valid = [regions.Area] > pi*(1.25*pxPerMm)^2;
regions = regions(valid);
angles = 0:179;
directions = [cosd(angles); sind(angles)];
M = struct('center',{},'measurements',{},'boundary',{});
for k = 1:numel(regions)
    projected = regions(k).ConvexHull * directions;
    widths = (max(projected,[],1)-min(projected,[],1))/pxPerMm;
    area = regions(k).Area/pxPerMm^2;
    [row,col] = ind2sub(size(foreground),regions(k).PixelIdxList);
    origin = [min(row)-1 min(col)-1];
    row = row-origin(1);
    col = col-origin(2);
    mask = false(max(row),max(col));
    mask(sub2ind(size(mask),row,col)) = true;
    boundaries = bwboundaries(mask,8,'noholes');
    assert(numel(boundaries)==1,'A segment contains multiple pieces.');
    M(k).boundary = boundaries{1} + origin;
    M(k).center = regions(k).Centroid + [xBounds(1)-1 yBounds(1)-1];
    M(k).measurements = [max(widths),min(widths),2*sqrt(area/pi),area];
end
end
