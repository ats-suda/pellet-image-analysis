function measure_pellet_edges(imageFolder, outputFolder)
% Estimate thickness from the revised, tray-free side photographs.
repository = fileparts(fileparts(mfilename('fullpath')));
if nargin < 1 || isempty(imageFolder)
    imageFolder = fullfile(repository,'examples','images');
end
if nargin < 2 || isempty(outputFolder)
    outputFolder = fullfile(repository,'results');
end
if ~isfolder(outputFolder)
    [created,message] = mkdir(outputFolder);
    assert(created,'Could not create output folder: %s',message);
end
files = compose("pellet_edge_%02d.jpg",1:5);
offset = [280 245 281 217 273];
centers = {
    [192 267 338 418 467 549 620 691 813 877 923 1018 1065 1144 1197 1242 1312 1382]
    [96 140 233 277 331 566 652 695 735 778 840 1006 1099 1292]
    [166 223 279 340 392 434 504 557 609 657 718 782 901 985 1045 1169 1215 1267 1303]
    [176 232 278 318 361 395 444 488 524 568 599 640 695 744 804 883 956 999 1060 1101 1197]
    [233 286 426 478 543 608 701 739 834 878 979 1120 1180]
};
faceOn = {[], [12 13 14], [2 7 19], [4 5 7 9 10 13], [9 13]};
clipped = {[18], [], [], [], []};
rulerX = [
    159 253 346 441 534 627 720 812 904 998 1092 1186
    135 224 313 402 488 575 663 750 837 925 1012 1099
    177 267 356 446 537 626 714 804 894 984 1074 1164
    118 204 289 374 459 544 628 712 797 881 966 1052
    170 259 347 435 522 609 695 781 869 956 1043 1132
];
photoIds = find(isfile(fullfile(imageFolder,files)));
assert(~isempty(photoIds),'No supported pellet_edge photographs in %s.',imageFolder);
raw = table();
n = numel(photoIds);
calibration = nan(n,5);
guide = figure('Color','white','Visible','off','Position',[55 55 1540 1060]);
cleanupGuide = onCleanup(@() close(guide));
page = tiledlayout(guide,n,1,'TileSpacing','compact','Padding','compact');
for row = 1:n
    i = photoIds(row);
    I = imread(fullfile(imageFolder,files(i)),'AutoOrient',true);
    if ismember(i,[1 4 5])
        I = rot90(I,2);
    end
    sx = size(I,2)/1400;
    sy = size(I,1)/1050;
    J = imresize(I,[1050 1400]);
    tick = findTicks(J,rulerX(i,:));
    t = 10:10:120;
    scaleFit = polyfit(t,tick*sx,1);
    slope = (tick(4:end)-tick(1:end-3))*sx/30;
    mids = (tick(4:end)+tick(1:end-3))*sx/2;
    [scaleY, peaks] = matVerticalScale(J,i,scaleFit(1)/sy);
    scaleY = scaleY*sy;
    if peaks == 0
        warning('PelletAnalysis:VerticalCalibrationFallback', ...
            'Photo %s: mat grid could not be calibrated. Using the ruler scale for both axes.', ...
            files(i));
    end
    calibration(row,:) = [scaleFit(1) min(slope) max(slope) scaleY peaks];

    base = round(offset(i)*sy);
    cropRows = base+(1:round(110*sy));
    assert(~isempty(cropRows) && cropRows(1)>0 && cropRows(end)<=size(I,1), ...
        'PelletAnalysis:InvalidCrop','Pellet row crop is outside photo %s.',files(i));
    roi = I(cropRows,:,:);
    red = imgaussfilt(double(roi(:,:,1)),1);
    green = imgaussfilt(double(roi(:,:,2)),1);
    xSeed = round(centers{i}*sx);
    m = numel(xSeed);
    reasons = repmat("measured",m,1);
    reasons(faceOn{i}) = "face_visible";
    reasons(clipped{i}) = "image_edge";
    [measurements,boundaries,seed,status] = segmentRow(red,green,xSeed,mids,slope,scaleY,sx,135);
    for j=1:m
        if reasons(j)=="measured" && status(j)~="ok"
            reasons(j) = status(j);
        end
    end
    kept = reasons=="measured";
    if ~any(kept)
        warning('PelletAnalysis:NoMeasurements', ...
            'Photo %s: no candidate yielded a usable measurement.',files(i));
    end
    % Include the nominal thickness and vary one setting at a time.
    % A missing or rejected contour makes the sensitivity range unavailable.
    alternateThresholds = [125 145];
    scenarioThickness = [measurements(:,1) NaN(m,numel(alternateThresholds))];
    for k = 1:numel(alternateThresholds)
        [scenario,~,~,scenarioStatus] = segmentRow(red,green,xSeed,mids,slope,scaleY,sx,alternateThresholds(k));
        validScenario = kept & scenarioStatus=="ok";
        scenarioThickness(validScenario,k+1) = scenario(validScenario,1);
    end
    sensitivity = max(scenarioThickness,[],2,'includemissing') - ...
        min(scenarioThickness,[],2,'includemissing');
    measurements(~kept,:) = NaN;
    sensitivity(~kept) = NaN;
    raw = [raw; table(repmat(files(i),m,1),(1:m)',reasons,seed(:,1),seed(:,2)+base, ...
        measurements(:,1),measurements(:,2),measurements(:,3),sensitivity, ...
        'VariableNames',{'Photo','Pellet_ID','Status','Oriented_X_px','Oriented_Y_px', ...
        'Thickness_mm','MaximumWidth_mm','ProjectedArea_mm2','SensitivityRange_mm'})]; %#ok<AGROW>
    ax = nexttile(page);
    imshow(roi,'Parent',ax);
    hold(ax,'on');
    for j = 1:m
        color = [.12 .98 .55];
        if ~kept(j)
            color = [1 .62 .23];
        end
        if ~isempty(boundaries{j})
            b = boundaries{j};
            plot(ax,b(:,2),b(:,1),'-','Color',color,'LineWidth',1);
        end
        x = xSeed(j);
        text(ax,x,100*sy,string(j),'FontSize',7,'HorizontalAlignment','center', ...
            'Color',color,'FontWeight','bold','BackgroundColor',[.16 .18 .18],'Margin',.5);
    end
    title(ax,sprintf('%s   |   %d measured / %d visible',strrep(files(i),'_','\_'),sum(kept),m), ...
        'FontSize',10);
    fprintf('%s scale (x / y) %.3f / %.3f, grid intervals %d, retained %d of %d\n', ...
        files(i),scaleFit(1),scaleY,peaks,sum(kept),m);
    fprintf('ticks: %s\n',mat2str(tick));
end
title(page,'Revised pellet side views | green: measured, orange: excluded');
output = 'pellet_edge_thickness';
writetable(raw,fullfile(outputFolder,output+"_measurements.csv"));
photo = [reshape(files(photoIds),[],1); "Pooled appearances"];
observed = zeros(n+1,1);
accepted = observed;
results = NaN(n+1,9);
for i=1:n+1
    rows = true(height(raw),1);
    if i<=n
        rows = raw.Photo==photo(i);
    end
    observed(i) = nnz(rows);
    v = raw.Thickness_mm(rows & raw.Status=="measured");
    accepted(i)=numel(v);
    if ~isempty(v)
        q = prctile(v,[25 50 75]);
        dv = raw.SensitivityRange_mm(rows & raw.Status=="measured");
        results(i,:) = [mean(v),std(v),min(v),q,max(v),median(dv,'omitnan'),max(dv,[],'omitnan')];
    end
end
summary = [table(photo,observed,accepted,'VariableNames',{'Photo','Visible','Measured'}), ...
    array2table(results,'VariableNames',{'Mean_mm','SampleSD_mm','Min_mm','Q1_mm', ...
    'Median_mm','Q3_mm','Max_mm','MedianSensitivity_mm','MaxSensitivity_mm'}), ...
    array2table([calibration; NaN(1,size(calibration,2))],'VariableNames',{'Ruler_px_per_mm', ...
    'MinLocalRuler_px_per_mm','MaxLocalRuler_px_per_mm','Vertical_px_per_mm','GridIntervals'})];
writetable(summary,fullfile(outputFolder,output+"_statistics.csv"));
disp(summary);
disp(groupsummary(raw,"Status"));
exportgraphics(guide,fullfile(outputFolder,output+"_overlay.png"),'Resolution',150);

fig = figure('Color','white','Visible','off','Position',[60 60 1120 450]);
cleanupFig = onCleanup(@() close(fig));
tiles = tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
ax = nexttile(tiles);
valid = raw.Status=="measured";
histogram(ax,raw.Thickness_mm(valid),'BinWidth',.15,'FaceColor',[.05 .44 .48],'EdgeColor','white');
if any(valid)
    xline(ax,results(end,5),'k--','Median');
end
xlabel(ax,'Projected thickness (mm)'); ylabel(ax,'Appearances');
title(ax,sprintf('Pooled distribution (n = %d)',accepted(end)));
grid(ax,'on');
ax = nexttile(tiles);
hold(ax,'on');
for i=1:n
    values = raw.Thickness_mm(valid & raw.Photo==files(photoIds(i)));
    if ~isempty(values)
        scatter(ax,repmat(i,numel(values),1),values,18,[.18 .53 .58],'filled','MarkerFaceAlpha',.38);
        plot(ax,i,median(values),'dk','MarkerFaceColor','k','MarkerSize',5);
    end
end
xticks(ax,1:n); xticklabels(ax,compose('%02d',photoIds));
xlim(ax,[.6 n+.4]); xlabel(ax,'Side photo'); ylabel(ax,'Projected thickness (mm)');
title(ax,'Individual measurements and photo medians'); grid(ax,'on');
exportgraphics(fig,fullfile(outputFolder,output+"_distribution.png"),'Resolution',150);
end

function ticks = findTicks(J, approximate)
gray = double(rgb2gray(J));
ticks = zeros(size(approximate));
for j=1:numel(approximate)
    p = approximate(j);
    probe = mean(gray(15:170,p+(-12:12)),2);
    onset = find(movmean(probe,3)>125,1);
    assert(~isempty(onset),'Ruler upper edge could not be found.');
    y = 14+onset;
    x = p+(-6:6);
    levels = mean(gray(y+(32:42),x),1);
    [~,k] = min(levels);
    ticks(j) = x(k);
end
assert(all(diff(ticks)>70 & diff(ticks)<112),'Check the assigned 10 mm ruler ticks.');
end

function [scale, intervals] = matVerticalScale(J, i, reference)
% Square mat grid beside the tray is the independent cross-check for the
% vertical scale. Fit a periodic sequence of strong horizontal grid lines.
windows = [600 750; 600 750; 600 750; 600 750; 600 750];
rowBounds = [205 580; 195 600; 231 598; 171 587; 227 507];
cols=windows(i,1):windows(i,2);
y=rowBounds(i,1):rowBounds(i,2);
red=double(J(y,cols,1));
green=double(J(y,cols,2));
v=movmean(median(green-red,2),3);
[pks,idx]=findpeaks(v,'MinPeakDistance',24,'MinPeakProminence',8);
p=10*reference;
bestScore=-Inf;
best=[];
for k=1:numel(idx)
    for d=linspace(.94*p,1.06*p,90)
        phase=(idx-idx(k))/d;
        matches=abs(phase-round(phase))<.048;
        if nnz(matches)<3
            continue
        end
        score=sum(min(pks(matches),100))-4*sum(abs(phase(matches)-round(phase(matches))));
        if score>bestScore
            bestScore=score;
            best=[round(phase(matches)) idx(matches)];
        end
    end
end
intervals=0;
scale=reference;
if ~isempty(best)
    fitCoefficients=polyfit(best(:,1),best(:,2),1);
    residual=best(:,2)-polyval(fitCoefficients,best(:,1));
    if max(abs(residual))<4
        scale=fitCoefficients(1)/10;
        intervals=size(best,1)-1;
    end
end
end

function [M,B,S,status] = segmentRow(red,green,xSeed,mids,slope,scaleY,s,threshold)
[h,w]=size(red);
foreground=red>threshold & red-green>-13;
foreground=imclose(foreground,strel('disk',2));
foreground=bwareaopen(foreground,160);
holes=imfill(foreground,'holes') & ~foreground;
foreground=foreground | (holes & ~bwareaopen(holes,80));
D=bwdist(~foreground);
seeds=false(h,w);
m=numel(xSeed);
S=nan(m,2);
status=repmat("unclear_contour",m,1);
for j=1:m
    x=xSeed(j);
    cols=max(1,x-round(5*s)):min(w,x+round(5*s));
    rows=1:h;
    v=D(rows,cols);
    [val,k]=max(v(:));
    if val>5*s
        [row,col]=ind2sub(size(v),k);
        S(j,:)=[cols(col) rows(row)];
        seeds(rows(row),cols(col))=true;
    end
end
L=watershed(imimposemin(-D,seeds | ~foreground));
L(~foreground)=0;
B=cell(m,1);
M=nan(m,3);
angles=0:179;
directions=[cosd(angles);sind(angles)];
for j=1:m
    if isnan(S(j,1))
        continue
    end
    id=L(S(j,2),S(j,1));
    if id==0
        continue
    end
    win=max(1,xSeed(j)-round(47*s)):min(w,xSeed(j)+round(47*s));
    mask=L(:,win)==id;
    components=bwconncomp(mask,8);
    if components.NumObjects~=1
        continue
    end
    region=regionprops(components,'ConvexHull','Area');
    if region.Area<400 || any(mask(:,[1,end]),'all') || any(mask([1,end],:),'all')
        continue
    end
    outline=bwboundaries(mask,8,'noholes');
    B{j}=outline{1}+[0 win(1)-1];
    sx=interp1(mids,slope,min(max(xSeed(j),min(mids)),max(mids)),'linear');
    p=(region.ConvexHull./[sx scaleY])*directions;
    width=max(p,[],1)-min(p,[],1);
    M(j,:)=[min(width) max(width) region.Area/(sx*scaleY)];
    if M(j,2) > 6.8
        status(j)="suspected_merge";
    else
        status(j)="ok";
    end
end
end
